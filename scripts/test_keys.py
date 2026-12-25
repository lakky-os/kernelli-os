#!/usr/bin/env python3
import os, subprocess, time, pty

env = os.environ.copy()
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"

FLOPPY = "/home/z/my-project/download/os/build/myos.img"
SERIAL_LOG = "/tmp/qemu_keys.log"

for f in [SERIAL_LOG, "/tmp/keys_boot.ppm", "/tmp/keys_run.ppm"]:
    if os.path.exists(f):
        try: os.unlink(f)
        except: pass

master, slave = pty.openpty()
proc = subprocess.Popen([
    "/home/z/my-project/tools/qemu-modules/qemu-system-i386",
    "-L", "/home/z/my-project/tools/qemu-bios",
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

def send(cmd, wait=0.2):
    os.write(master, (cmd + "\n").encode())
    time.sleep(wait)
    out = b""
    try:
        while True:
            chunk = os.read(master, 8192)
            if not chunk: break
            out += chunk
    except BlockingIOError: pass
    return out.decode(errors="replace")

# Wait for boot
print("Waiting 12s...")
time.sleep(12)
send("screendump /tmp/keys_boot.ppm")
time.sleep(1)

# Type each key and watch the response
print("\n=== TYPING ===")
for k in ["r","u","n","space","w","m","dot","b","i","n","ret"]:
    resp = send(f"sendkey {k}", wait=0.3)
    print(f"sendkey {k!r} -> {resp!r}")

# Wait for execution
print("\n=== Waiting 8s ===")
time.sleep(8)
send("screendump /tmp/keys_run.ppm")
time.sleep(1)

# Type ESC to exit (if wm is running)
print("Sending ESC...")
send("sendkey esc", wait=0.5)
time.sleep(1)

send("quit")
time.sleep(0.5)
try: proc.wait(timeout=3)
except subprocess.TimeoutExpired: proc.kill()

# Convert
print("\n=== SCREENSHOTS ===")
for name in ["/tmp/keys_boot", "/tmp/keys_run"]:
    ppm = name + ".ppm"
    png = name + ".png"
    if os.path.exists(ppm):
        try:
            from PIL import Image
            img = Image.open(ppm)
            img.save(png)
            w, h = img.size
            from collections import Counter
            pixels = list(img.getdata())
            cc = Counter(pixels)
            print(f"{name}: {w}x{h}, top: {cc.most_common(3)}")
        except Exception as e:
            print(f"Error: {e}")
