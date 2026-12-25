#!/usr/bin/env python3
import os, subprocess, time, pty

QEMU_BIN = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"
FLOPPY = "/home/z/my-project/download/os/build/myos.img"
SERIAL_LOG = "/tmp/qemu_floppy.log"

env = os.environ.copy()
env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"

for f in [SERIAL_LOG]:
    if os.path.exists(f):
        os.unlink(f)

# Use STDIO for serial too — see what's happening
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

# Wait for boot
print("Waiting 10s for boot...")
time.sleep(10)
send("screendump /tmp/floppy_boot.ppm")
time.sleep(1)
send("quit")
time.sleep(0.5)
try:
    proc.wait(timeout=3)
except subprocess.TimeoutExpired:
    proc.kill()

print("\n=== SERIAL ===")
if os.path.exists(SERIAL_LOG):
    with open(SERIAL_LOG, "r", errors="replace") as f:
        c = f.read()
        print(f"({len(c)} bytes)")
        print(c[-2000:])
