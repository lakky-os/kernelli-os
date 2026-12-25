import os, subprocess, time, pty
QEMU_BIN = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"
IMG = "/home/z/my-project/download/os/build/helenos.img"
env = os.environ.copy()
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"
master, slave = pty.openpty()
proc = subprocess.Popen([
    QEMU_BIN, "-L", QEMU_BIOS,
    "-drive", f"file={IMG},format=raw,if=floppy",
    "-boot", "a", "-m", "64",
    "-display", "none",
    "-monitor", "stdio",
    "-serial", "file:/tmp/helenos_real.log",
], stdin=slave, stdout=slave, stderr=slave, env=env)
os.close(slave)
time.sleep(0.5)
os.set_blocking(master, False)
try: os.read(master, 4096)
except: pass

# Take screenshots at 5s, 10s, 15s
for t, label in [(5, "5s"), (5, "10s"), (5, "15s")]:
    time.sleep(t)
    try:
        os.write(master, f"screendump /tmp/helenos_real_{label}.ppm\n".encode())
        time.sleep(1)
    except: pass

try:
    os.write(master, b"quit\n")
    time.sleep(1)
except: pass
try: proc.terminate(); proc.wait(timeout=3)
except: proc.kill()
os.close(master)

from PIL import Image
for label in ["5s", "10s", "15s"]:
    src = f"/tmp/helenos_real_{label}.ppm"
    dst = f"/tmp/helenos_real_{label}.png"
    if os.path.exists(src):
        img = Image.open(src)
        img.save(dst)
        print(f"Screenshot {label}: {os.path.getsize(dst)}b")

print("=== SERIAL ===")
if os.path.exists("/tmp/helenos_real.log"):
    data = open("/tmp/helenos_real.log", "rb").read()
    print(f"Serial: {len(data)} bytes")
    if data: print(data[:2000])
