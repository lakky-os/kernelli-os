#!/usr/bin/env python3
"""Test mouse click on Files button. Use small relative moves to position
cursor precisely. The mouse starts at (0,0) after QEMU init.
"""
import os, subprocess, time, pty

QEMU_BIN = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"
FLOPPY = "/home/z/my-project/download/os/build/myos.img"
SERIAL_LOG = "/tmp/qemu_wm.log"

env = os.environ.copy()
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"

for f in [SERIAL_LOG] + [f"/tmp/m{i}.ppm" for i in range(3)] + [f"/tmp/m{i}.png" for i in range(3)]:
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

def send(cmd, wait=0.15):
    os.write(master, (cmd + "\n").encode())
    time.sleep(wait)

# Wait for boot
print("Waiting 15s for boot...")
time.sleep(15)
send("screendump /tmp/m0.ppm", wait=1.0)
print("Shot 0 (initial state)")

# Files button is at x=164..254, y=738..768 (center ~209, 753)
# Start at (0,0). Move there with small steps.
# x: 0 -> 209 = need +209 in x
# y: 0 -> 753 = need +753 in y
print("Moving mouse to (209, 753)...")
# Single move — QEMU will split into multiple packets if needed
send("mouse_move 209 753", wait=0.5)
time.sleep(0.5)
send("screendump /tmp/m1.ppm", wait=1.0)
print("Shot 1 (mouse over Files button)")

# Click
print("Clicking...")
send("mouse_button 1", wait=0.3)
send("mouse_button 0", wait=0.3)
time.sleep(1)
send("screendump /tmp/m2.ppm", wait=1.0)
print("Shot 2 (after click)")

# Quit
send("quit")
time.sleep(0.5)
try:
    proc.wait(timeout=3)
except subprocess.TimeoutExpired:
    proc.kill()
os.close(master)

from PIL import Image
for i in range(3):
    src = f"/tmp/m{i}.ppm"
    dst = f"/tmp/m{i}.png"
    if os.path.exists(src):
        try:
            img = Image.open(src)
            img.save(dst)
            print(f"Converted {src} -> {dst}")
        except Exception as e:
            print(f"Convert failed: {e}")
