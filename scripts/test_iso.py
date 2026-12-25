import os, subprocess, time, pty
QEMU_BIN = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"
ISO = "/home/z/my-project/download/helenos.iso"
env = os.environ.copy()
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"
master, slave = pty.openpty()
proc = subprocess.Popen([
    QEMU_BIN, "-L", QEMU_BIOS,
    "-cdrom", ISO, "-boot", "d", "-m", "64",
    "-display", "none", "-monitor", "stdio",
    "-serial", "file:/tmp/iso_test.log",
], stdin=slave, stdout=slave, stderr=slave, env=env)
os.close(slave)
time.sleep(0.5)
os.set_blocking(master, False)
try: os.read(master, 4096)
except: pass
time.sleep(10)
try:
    os.write(master, b"screendump /tmp/iso_test.ppm\n")
    time.sleep(2)
except: pass
try:
    os.write(master, b"quit\n")
    time.sleep(1)
except: pass
try: proc.terminate(); proc.wait(timeout=3)
except: proc.kill()
os.close(master)
from PIL import Image
if os.path.exists("/tmp/iso_test.ppm"):
    img = Image.open("/tmp/iso_test.ppm")
    img.save("/tmp/iso_test.png")
    print(f"Screenshot: {os.path.getsize('/tmp/iso_test.png')}b")
print("=== SERIAL ===")
if os.path.exists("/tmp/iso_test.log"):
    data = open("/tmp/iso_test.log", "rb").read()
    print(f"Serial: {len(data)} bytes")
    if data: print(data[:1000])
