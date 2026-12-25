#!/usr/bin/env python3
"""QEMU + QMP: загрузка, ожидание маркера, screendump (PNG)."""
import json, os, socket, subprocess, sys, time, glob

B = "/home/z/my-project/build"
MEDIA = sys.argv[1] if len(sys.argv) > 1 else "iso"
FW = sys.argv[2] if len(sys.argv) > 2 else "bios"
WAIT_MARKER = os.environ.get("WAIT_MARKER", "")
SHOT = os.environ.get("SHOT", "/tmp/shot.ppm")
LOG = os.environ.get("LOG", "/tmp/qemu-serial.log")
BOOT_WAIT = int(os.environ.get("BOOT_WAIT", "180"))

env = dict(os.environ)
env["LD_LIBRARY_PATH"] = (f"{B}/tools/qemu/usr/lib/x86_64-linux-gnu:"
                          f"{B}/tools/bin/usr/lib/x86_64-linux-gnu")
qemu = [f"{B}/tools/qemu/usr/bin/qemu-system-x86_64",
        "-machine", "pc", "-m", "2048", "-smp", "2", "-display", "none",
        "-L", f"{B}/tools/qemu/usr/share/qemu",
        "-L", f"{B}/tools/qemu/usr/share/seabios",
        "-L", f"{B}/tools/qemu/usr/share/vgabios"]
if FW == "ovmf":
    os.makedirs(f"{B}/ovf", exist_ok=True)
    subprocess.run(["cp", f"{B}/tools/qemu/usr/share/OVMF/OVMF_CODE_4M.fd", f"{B}/ovf/CODE.fd"], check=True)
    subprocess.run(["cp", f"{B}/tools/qemu/usr/share/OVMF/OVMF_VARS_4M.fd", f"{B}/ovf/VARS.fd"], check=True)
    qemu += ["-drive", f"if=pflash,format=raw,readonly=on,file={B}/ovf/CODE.fd",
             "-drive", f"if=pflash,format=raw,file={B}/ovf/VARS.fd"]
qemu += [f"-{'cdrom' if MEDIA=='iso' else 'drive'}", f"{B}/icelive.{MEDIA}" if MEDIA=="iso" else f"file={B}/icelive.img,format=raw,if=ide",
         "-serial", f"file:{LOG}", "-qmp", "unix:/tmp/qmp.sock,server,nowait"]

for f in ("/tmp/qmp.sock", LOG):
    if os.path.exists(f):
        os.unlink(f)
open(LOG, "wb").close()

proc = subprocess.Popen(qemu, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL, env=env)

# ждём QMP-сокет
for _ in range(100):
    if os.path.exists("/tmp/qmp.sock"):
        break
    time.sleep(0.1)
sock = socket.socket(socket.AF_UNIX)
sock.connect("/tmp/qmp.sock")
f = sock.makefile("rwb")

def readmsg():
    line = b""
    while True:
        c = f.read(1)
        if not c:
            return None
        line += c
        if line.endswith(b"\n"):
            return json.loads(line)

def cmd(cid, **kw):
    kw["id"] = cid
    f.write((json.dumps(kw) + "\n").encode()); f.flush()
    while True:
        m = readmsg()
        if m is None: return None
        if m.get("id") == cid: return m

readmsg()  # greeting
cmd(1, execute="qmp_capabilities")
print("QMP готов")

marker_found = False
deadline = time.time() + BOOT_WAIT
while time.time() < deadline:
    time.sleep(2)
    if WAIT_MARKER:
        try:
            data = open(LOG, "rb").read()
            if WAIT_MARKER.encode() in data:
                marker_found = True
                print(f"маркер найден: {WAIT_MARKER}")
                time.sleep(int(os.environ.get("SLEEP_AFTER", "15")))
                break
        except FileNotFoundError:
            pass
    if proc.poll() is not None:
        print("QEMU завершился"); break

r = cmd(2, execute="screendump", arguments={"filename": SHOT})
print("screendump:", r)
proc.kill()

if SHOT.endswith(".ppm"):
    try:
        from PIL import Image
        img = Image.open(SHOT)
        png = SHOT.replace(".ppm", ".png")
        img.save(png)
        print("PNG:", png, os.path.getsize(png))
    except Exception as e:
        print("PIL нет:", e, "PPM:", os.path.getsize(SHOT))
print("marker_found =", marker_found)
