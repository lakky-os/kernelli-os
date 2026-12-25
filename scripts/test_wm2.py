#!/usr/bin/env python3
import os, subprocess, time, pty

QEMU_BIN = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"
FLOPPY = "/home/z/my-project/download/os/build/myos.img"
SERIAL_LOG = "/tmp/qemu_wm2.log"

env = os.environ.copy()
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"

for f in [SERIAL_LOG, "/tmp/wm2_boot.ppm", "/tmp/wm2_run.ppm", "/tmp/wm2_run.png", "/tmp/wm2_moved.ppm"]:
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
except BlockingIOError: pass

def send(cmd, wait=0.15):
    os.write(master, (cmd + "\n").encode())
    time.sleep(wait)
    try: return os.read(master, 8192).decode(errors="replace")
    except BlockingIOError: return ""

# Wait for boot to complete
print("Waiting 15s for boot...")
time.sleep(15)
send("screendump /tmp/wm2_boot.ppm")
time.sleep(1)

# Type "run wm.bin" slowly
print("Sending: run wm.bin (slow)")
keys = ["r","u","n","spc","w","m","dot","b","i","n","ret"]
for k in keys:
    send(f"sendkey {k}", wait=0.2)

# Wait LONG for wm to load (FAT12 reads are slow)
print("Waiting 10s for wm to load...")
time.sleep(10)
send("screendump /tmp/wm2_run.ppm")
time.sleep(1)

# Move the mouse
print("Moving mouse to (50,50)...")
send("mouse_move 50 50", wait=1)
time.sleep(2)
send("screendump /tmp/wm2_moved.ppm")
time.sleep(1)

send("quit")
time.sleep(0.5)
try: proc.wait(timeout=3)
except subprocess.TimeoutExpired: proc.kill()

print("\n=== SERIAL ===")
if os.path.exists(SERIAL_LOG):
    with open(SERIAL_LOG, "r", errors="replace") as f:
        c = f.read()
        print(f"({len(c)} bytes total)")
        print(c[-3000:])

# Convert all PPMs to PNG
print("\n=== SCREENSHOTS ===")
for name in ["/tmp/wm2_boot", "/tmp/wm2_run", "/tmp/wm2_moved"]:
    ppm = name + ".ppm"
    png = name + ".png"
    if os.path.exists(ppm):
        try:
            from PIL import Image
            img = Image.open(ppm)
            img.save(png)
            w, h = img.size
            pixels = list(img.getdata())
            from collections import Counter
            cc = Counter(pixels)
            print(f"{name}: {w}x{h}")
            for col, cnt in cc.most_common(5):
                print(f"  {col}: {cnt}")
        except Exception as e:
            print(f"Error for {name}: {e}")
