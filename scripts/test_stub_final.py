import os, subprocess, time, pty
QEMU_BIN = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"
IMG = "/home/z/my-project/download/os/build/helenos_stub.img"
env = os.environ.copy()
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"
master, slave = pty.openpty()
proc = subprocess.Popen([
    QEMU_BIN, "-L", QEMU_BIOS,
    "-drive", f"file={IMG},format=raw,if=floppy",
    "-boot", "a", "-m", "32",
    "-display", "none",
    "-monitor", "stdio",
    "-serial", "file:/tmp/stub_final.log",
], stdin=slave, stdout=slave, stderr=slave, env=env)
os.close(slave)
time.sleep(0.5)
os.set_blocking(master, False)
try: os.read(master, 4096)
except: pass
time.sleep(5)
try:
    os.write(master, b"screendump /tmp/stub_final.ppm\n")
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
if os.path.exists("/tmp/stub_final.ppm"):
    img = Image.open("/tmp/stub_final.ppm")
    img.save("/tmp/stub_final.png")
    print(f"Screenshot: {os.path.getsize('/tmp/stub_final.png')}b")
