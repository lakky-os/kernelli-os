#!/usr/bin/env python3
"""Тест: грузит ISO в QEMU с virtio-gpu-pci, ждёт, пишет screendump и лог."""
import os, subprocess, time, sys, pty

QEMU_BIN = "/tmp/my-project/tools/bin/qemu-system-x86_64"
QEMU_BIOS = "/tmp/my-project/tools/qemu-bios"
ISO = sys.argv[1] if len(sys.argv) > 1 else "/home/z/my-project/download/kernelios.iso"
OUT = sys.argv[2] if len(sys.argv) > 2 else "/tmp/vg_test"
WAIT = int(sys.argv[3]) if len(sys.argv) > 3 else 35
EXTRA = sys.argv[4].split() if len(sys.argv) > 4 else []

env = os.environ.copy()
env["LD_LIBRARY_PATH"] = "/tmp/my-project/tools/libs"
env["QEMU_MODULE_DIR"] = "/tmp/my-project/tools/qemu-modules"

log = OUT + ".log"
cmd = [QEMU_BIN, "-L", QEMU_BIOS,
       "-cdrom", ISO, "-boot", "d", "-m", "1024",
       "-display", "none", "-vga", "none",
       "-device", "virtio-gpu-pci",
       "-serial", "file:" + log] + EXTRA
print("CMD:", " ".join(cmd))
proc = subprocess.Popen(cmd, env=env,
                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(WAIT)
try:
    proc.terminate(); proc.wait(timeout=5)
except Exception:
    proc.kill()
print("=== boot log (grep) ===")
if os.path.exists(log):
    data = open(log, "rb").read().decode(errors="replace")
    lines = data.splitlines()
    for ln in lines:
        low = ln.lower()
        if any(k in low for k in ("virtio_gpu", "virtio-gpu", "fb0", "fbcon", "dri", "drm",
                                   "no fb", "x11", "xorg", "kerne", "console", "framebuffer",
                                   "run /init", "fatal", "started!")):
            print(ln)
    print("--- tail ---")
    for ln in lines[-15:]:
        print(ln)
