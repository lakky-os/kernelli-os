#!/usr/bin/env python3
"""shot2.py — QEMU + QMP: загрузка (BIOS/OVMF/прямая ядра), серия скриншотов,
   клик мышью через usb-tablet (absolute), маркеры по serial-логу.
   Пример:
     shot2.py iso /tmp/render grub "t=7:grub.png;t=12:grub2.png"
     shot2.py iso /tmp/render menu "t=0:boot.png" --kernel --append "testmenu=1" \
             --marker OPENBOX-STARTED --sleep-after 9 --click 3,96.5 --click-shot menu.png
"""
import json, os, socket, subprocess, sys, time

B = "/home/z/my-project/build"
Q = f"{B}/tools/qemu/usr/bin/qemu-system-x86_64"

def die(msg):
    print("!!", msg); sys.exit(1)

media = sys.argv[1] if len(sys.argv) > 1 else "iso"
outdir = sys.argv[2] if len(sys.argv) > 2 else "/tmp/render"
shots_spec = sys.argv[3] if len(sys.argv) > 3 else "t=20:shot.png"
rest = sys.argv[4:]
opts = {"kernel": False, "append": "", "marker": "", "sleep_after": "12",
        "click": None, "click_shot": "click.png", "ovmf": False,
        "boot_wait": "240"}
i = 0
while i < len(rest):
    a = rest[i]
    if a == "--kernel": opts["kernel"] = True
    elif a == "--append": i += 1; opts["append"] = rest[i]
    elif a == "--marker": i += 1; opts["marker"] = rest[i]
    elif a == "--sleep-after": i += 1; opts["sleep_after"] = rest[i]
    elif a == "--click": i += 1; opts["click"] = rest[i]
    elif a == "--click-shot": i += 1; opts["click_shot"] = rest[i]
    elif a == "--ovmf": opts["ovmf"] = True
    elif a == "--boot-wait": i += 1; opts["boot_wait"] = rest[i]
    i += 1

MARKER = opts["marker"]
os.makedirs(outdir, exist_ok=True)
LOG = f"{outdir}/serial-{os.path.basename(outdir)}.log"

env = dict(os.environ)
env["LD_LIBRARY_PATH"] = (f"{B}/tools/qemu/usr/lib/x86_64-linux-gnu:"
                          f"{B}/tools/bin/usr/lib/x86_64-linux-gnu")
qemu = [Q, "-machine", "pc", "-m", "2048", "-smp", "2", "-display", "none",
        "-usb", "-device", "usb-tablet",
        "-L", f"{B}/tools/qemu/usr/share/qemu",
        "-L", f"{B}/tools/qemu/usr/share/seabios",
        "-L", f"{B}/tools/qemu/usr/share/vgabios"]
if opts["ovmf"]:
    os.makedirs(f"{B}/ovf", exist_ok=True)
    subprocess.run(["cp", f"{B}/tools/qemu/usr/share/OVMF/OVMF_CODE_4M.fd", f"{B}/ovf/CODE.fd"], check=True)
    subprocess.run(["cp", f"{B}/tools/qemu/usr/share/OVMF/OVMF_VARS_4M.fd", f"{B}/ovf/VARS.fd"], check=True)
    qemu += ["-drive", f"if=pflash,format=raw,readonly=on,file={B}/ovf/CODE.fd",
             "-drive", f"if=pflash,format=raw,file={B}/ovf/VARS.fd"]
if opts["kernel"]:
    qemu += ["-kernel", f"{B}/isotree/boot/vmlinuz",
             "-initrd", f"{B}/isotree/boot/initrd.xz"]
    if opts["append"]:
        qemu += ["-append", opts["append"]]
if media == "iso":
    qemu += ["-cdrom", f"{B}/icelive.iso"]
else:
    qemu += ["-drive", f"file={B}/icelive.img,format=raw,if=ide"]
qemu += ["-serial", f"file:{LOG}", "-qmp", "unix:/tmp/qmp2.sock,server,nowait"]

for f in ("/tmp/qmp2.sock", LOG):
    if os.path.exists(f):
        os.unlink(f)
open(LOG, "wb").close()

proc = subprocess.Popen(qemu, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL, env=env)
for _ in range(100):
    if os.path.exists("/tmp/qmp2.sock"):
        break
    time.sleep(0.1)
sock = socket.socket(socket.AF_UNIX)
sock.connect("/tmp/qmp2.sock")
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

readmsg()
cmd(1, execute="qmp_capabilities")
print("QMP готов")

def shot(name):
    p = os.path.join(outdir, name)
    cmd(2, execute="screendump", arguments={"filename": p + ".ppm"})
    from PIL import Image
    try:
        Image.open(p + ".ppm").save(p)
        os.remove(p + ".ppm")
        print("скриншот:", p, os.path.getsize(p))
    except Exception as e:
        print("shot fail:", e)

def click(fx, fy, btn="left"):
    """клик по относительным координатам (доля экрана) через usb-tablet"""
    x = int(fx / 100.0 * 32767)
    y = int(fy / 100.0 * 32767)
    cmd(3, execute="input-send-event", arguments={"events": [
        {"type": "abs", "data": {"axis": "x", "value": x}}]})
    cmd(4, execute="input-send-event", arguments={"events": [
        {"type": "abs", "data": {"axis": "y", "value": y}}]})
    time.sleep(0.5)
    cmd(5, execute="input-send-event", arguments={"events": [
        {"type": "btn", "data": {"down": True, "button": btn}}]})
    time.sleep(0.25)
    cmd(6, execute="input-send-event", arguments={"events": [
        {"type": "btn", "data": {"down": False, "button": btn}}]})
    print(f"клик: ({fx}%, {fy}%, {btn})")

t0 = time.time()
plan = []
for item in shots_spec.split(";"):
    if not item: continue
    t, name = item.split(":", 1)
    plan.append((float(t.replace("t=", "").strip()), name.strip()))

marker_done = False
deadline = time.time() + int(opts["boot_wait"])
idx = 0
while (idx < len(plan) or (MARKER and not marker_done)) and time.time() < deadline:
    time.sleep(0.5)
    now = time.time() - t0
    while idx < len(plan) and plan[idx][0] <= now:
        shot(plan[idx][1])
        idx += 1
    if MARKER and not marker_done:
        try:
            data = open(LOG, "rb").read()
            if MARKER.encode() in data:
                marker_done = True
                print(f"маркер найден на {now:.0f}-й секунде")
                time.sleep(float(opts["sleep_after"]))
                if opts["click"]:
                    parts = opts["click"].split(",")
                    fx, fy = parts[0], parts[1]
                    btn = parts[2] if len(parts) > 2 else "left"
                    click(float(fx), float(fy), btn)
                    time.sleep(3)
                    shot(opts["click_shot"])
                else:
                    shot("final.png")
                break
        except FileNotFoundError:
            pass
    if proc.poll() is not None:
        print("QEMU завершился сам"); break

proc.kill()
print("marker_done =", marker_done)
