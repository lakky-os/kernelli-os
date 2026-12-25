import os, subprocess, time, pty
QEMU_BIN = "/tmp/my-project/qemu-fake/usr/bin/qemu-system-i386"
QEMU_BIOS = "/tmp/my-project/qemu-fake/usr/share/qemu"
ISO = "/home/z/my-project/download/helenos_vesa.iso"
env = os.environ.copy()
env["LD_LIBRARY_PATH"] = "/tmp/my-project/tools/libs:/tmp/my-project/qemu-lib"
master, slave = pty.openpty()
proc = subprocess.Popen([
    QEMU_BIN, "-L", QEMU_BIOS,
    "-cdrom", ISO, "-boot", "d", "-m", "64",
    "-display", "none", "-monitor", "stdio",
    "-serial", "file:/tmp/vesa_iso.log",
], stdin=slave, stdout=slave, stderr=slave, env=env)
os.close(slave)
time.sleep(0.5)
os.set_blocking(master, False)
try: os.read(master, 4096)
except: pass
time.sleep(10)
try:
    os.write(master, b"screendump /tmp/vesa_iso.ppm\n")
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
if os.path.exists("/tmp/vesa_iso.ppm"):
    img = Image.open("/tmp/vesa_iso.ppm")
    img.save("/tmp/vesa_iso.png")
    print(f"Screenshot: {os.path.getsize('/tmp/vesa_iso.png')}b")
print("=== SERIAL ===")
if os.path.exists("/tmp/vesa_iso.log"):
    data = open("/tmp/vesa_iso.log", "rb").read()
    print(f"Serial: {len(data)} bytes")
    if data: print(data[:1000])
