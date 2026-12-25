#!/usr/bin/env python3
"""Boot MyOS, wait for wm.bin to start via autoplay.sys, screenshot,
then click the Files taskbar button and screenshot again.
"""
import os, subprocess, time, pty

QEMU_BIN = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"
FLOPPY = "/home/z/my-project/download/os/build/myos.img"
SERIAL_LOG = "/tmp/qemu_wm.log"

env = os.environ.copy()
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"

for f in [SERIAL_LOG, "/tmp/shot1_boot.ppm", "/tmp/shot2_files.ppm",
          "/tmp/shot1_boot.png", "/tmp/shot2_files.png"]:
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
    print("GREETING:", os.read(master, 4096).decode(errors="replace")[:200])
except BlockingIOError:
    pass

def send(cmd, wait=0.15):
    os.write(master, (cmd + "\n").encode())
    time.sleep(wait)
    try: return os.read(master, 8192).decode(errors="replace")
    except BlockingIOError: return ""

# Wait for autoplay.sys to run wm.bin
print("Waiting 15s for boot + wm.bin auto-start...")
time.sleep(15)
send("screendump /tmp/shot1_boot.ppm")
time.sleep(1)

# Click on the Files button in the taskbar.
# Taskbar is at y=738..768. Files button x is at:
#   TB_START_X + TB_START_W + TB_BTN_GAP + TB_BTN_W + TB_BTN_GAP + (TB_BTN_W/2)
# = 6 + 60 + 4 + 90 + 4 + 45 = 209
# y = 738 + 15 = 753
print("Clicking Files button at (209, 753)...")
send("mouse_move 209 753", wait=0.4)
time.sleep(0.5)
send("mouse_button 1", wait=0.3)  # press
time.sleep(0.3)
send("mouse_button 0", wait=0.3)  # release
time.sleep(1)
send("screendump /tmp/shot2_files.ppm")
time.sleep(1)

# Quit
send("quit")
time.sleep(0.5)
try:
    proc.wait(timeout=3)
except subprocess.TimeoutExpired:
    proc.kill()
os.close(master)

# Convert PPMs to PNG
from PIL import Image
for src, dst in [("/tmp/shot1_boot.ppm", "/tmp/shot1_boot.png"),
                 ("/tmp/shot2_files.ppm", "/tmp/shot2_files.png")]:
    if os.path.exists(src):
        try:
            img = Image.open(src)
            img.save(dst)
            print(f"Converted {src} ({os.path.getsize(src)}b) -> {dst} ({os.path.getsize(dst)}b)")
        except Exception as e:
            print(f"Convert failed for {src}: {e}")

# Print serial log tail
print("\n=== SERIAL LOG (last 2000 bytes) ===")
if os.path.exists(SERIAL_LOG):
    with open(SERIAL_LOG, "r", errors="replace") as f:
        content = f.read()
        print(f"(total {len(content)} bytes)")
        print(content[-2000:])
