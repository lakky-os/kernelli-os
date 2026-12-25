#!/usr/bin/env python3
"""Boot MyOS, wait for wm.bin to start, then test taskbar clicks with detailed monitoring."""
import os, subprocess, time, pty

QEMU_BIN = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"
FLOPPY = "/home/z/my-project/download/os/build/myos.img"
SERIAL_LOG = "/tmp/qemu_wm.log"

env = os.environ.copy()
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"

for f in [SERIAL_LOG] + [f"/tmp/shot{i}.png" for i in range(5)] + [f"/tmp/shot{i}.ppm" for i in range(5)]:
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

def send(cmd, wait=0.2):
    os.write(master, (cmd + "\n").encode())
    time.sleep(wait)
    out = b""
    try:
        while True:
            chunk = os.read(master, 4096)
            if not chunk: break
            out += chunk
    except BlockingIOError:
        pass
    return out.decode(errors="replace")

# Wait for boot
print("Waiting 15s for boot...")
time.sleep(15)
print("BOOT SCREENSHOT:")
print(send("screendump /tmp/shot0.ppm", wait=1.0)[:200])

# Send a series of relative mouse moves to position cursor near (200, 750)
# Start from wherever the mouse is (probably 0,0 after init) and move down-right
# Use small increments to ensure the OS sees many IRQs and updates position
print("\n=== Moving mouse to (200, 750) ===")
# Move right
for dx in [50, 50, 50, 50]:
    send(f"mouse_move {dx} 0", wait=0.05)
# Move down (QEMU y is inverted? actually QEMU's mouse_move dy positive = down)
for dy in [50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50, 50]:
    send(f"mouse_move 0 {dy}", wait=0.05)
time.sleep(0.5)
print("AFTER MOVE SCREENSHOT:")
print(send("screendump /tmp/shot1.ppm", wait=1.0)[:200])

# Press and release left button
print("\n=== Clicking left button ===")
print("Press:", send("mouse_button 1", wait=0.3)[:200])
print("Release:", send("mouse_button 0", wait=0.3)[:200])
time.sleep(1)
print("AFTER CLICK SCREENSHOT:")
print(send("screendump /tmp/shot2.ppm", wait=1.0)[:200])

# Try clicking again (different position - more towards center of Files button)
print("\n=== Move & click again ===")
send("mouse_move 20 0", wait=0.1)  # nudge right
time.sleep(0.3)
print("Press:", send("mouse_button 1", wait=0.3)[:200])
print("Release:", send("mouse_button 0", wait=0.3)[:200])
time.sleep(1)
print(send("screendump /tmp/shot3.ppm", wait=1.0)[:200])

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
for i in range(4):
    src = f"/tmp/shot{i}.ppm"
    dst = f"/tmp/shot{i}.png"
    if os.path.exists(src):
        try:
            img = Image.open(src)
            img.save(dst)
            print(f"Converted {src} -> {dst} ({os.path.getsize(dst)}b)")
        except Exception as e:
            print(f"Convert failed for {src}: {e}")

# Print serial log
print("\n=== SERIAL LOG ===")
if os.path.exists(SERIAL_LOG):
    with open(SERIAL_LOG, "r", errors="replace") as f:
        print(f.read())
