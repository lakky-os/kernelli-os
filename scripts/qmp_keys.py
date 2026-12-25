#!/usr/bin/env python3
"""QEMU + QMP: загрузка, ожидание маркера, опциональные нажатия клавиш, screendump'ы.

env: MEDIA=iso|img, FW=bios|ovmf, WAIT_MARKER (serial), SLEEP_AFTER,
     KEYS — JSON-массив шагов [{"keys":["alt","m"],"wait":2}, ...] (после маркера),
     EARLY_KEYS — JSON-массив шагов (от старта, через EARLY_KEYS_WAIT сек),
     EARLY_KEYS_WAIT, SHOT (первый дамп), SHOT2 (после KEYS), LOG, AUDIO=1 (intel-hda+wav).
"""
import json, os, socket, subprocess, sys, time

B = "/home/z/my-project/build"
MEDIA = os.environ.get("MEDIA", "iso")
FW = os.environ.get("FW", "bios")
WAIT_MARKER = os.environ.get("WAIT_MARKER", "")
SLEEP_AFTER = int(os.environ.get("SLEEP_AFTER", "12"))
KEYS = os.environ.get("KEYS", "")
EARLY_KEYS = os.environ.get("EARLY_KEYS", "")
EARLY_KEYS_WAIT = float(os.environ.get("EARLY_KEYS_WAIT", "4.5"))
SHOT = os.environ.get("SHOT", "/tmp/shot.ppm")
SHOT2 = os.environ.get("SHOT2", "")
LOG = os.environ.get("LOG", "/tmp/qemu-serial.log")
BOOT_WAIT = int(os.environ.get("BOOT_WAIT", "300"))
AUDIO = os.environ.get("AUDIO", "0")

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
if AUDIO == "1":
    qemu += ["-audiodev", "wav,id=snd0,path=/tmp/qemu-audio.wav",
             "-device", "intel-hda", "-device", "hda-duplex,audiodev=snd0"]
qemu += ["-usb", "-device", "usb-tablet"]
qemu += [f"-{'cdrom' if MEDIA=='iso' else 'drive'}",
         f"{B}/icelive.iso" if MEDIA == "iso" else f"file={B}/icelive.img,format=raw,if=ide",
         "-serial", f"file:{LOG}", "-qmp", "unix:/tmp/qmp.sock,server,nowait"]

for f_ in ("/tmp/qmp.sock", LOG):
    if os.path.exists(f_):
        os.unlink(f_)
open(LOG, "wb").close()

proc = subprocess.Popen(qemu, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL, env=env)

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

def send_keys(seq):
    keys = [{"type": "qcode", "data": k} for k in seq]
    cmd(900, execute="send-key", arguments={"keys": keys})

ASSUMED_CENTER = (640, 400)

def click(step):
    """Клик мышью: {"click":"left|right","moveto":[x,y]} — usb-tablet, абсолютные координаты."""
    tx, ty = step.get("moveto", (640, 400))
    ax = int(tx * 0x7FFF / 1280)
    ay = int(ty * 0x7FFF / 800)
    ev = [{"type": "abs", "data": {"axis": "x", "value": ax}},
          {"type": "abs", "data": {"axis": "y", "value": ay}}]
    r = cmd(901, execute="input-send-event", arguments={"events": ev})
    if r.get("error"): print("move err:", r["error"])
    time.sleep(0.5)
    btnname = "left" if step.get("click", "left") == "left" else "right"
    btn = [{"type": "btn", "data": {"down": True, "button": btnname}},
           {"type": "btn", "data": {"down": False, "button": btnname}}]
    r = cmd(902, execute="input-send-event", arguments={"events": btn})
    if r.get("error"): print("btn err:", r["error"])

readmsg()
cmd(1, execute="qmp_capabilities")
print("QMP готов")

# ранние клавиши (например, выбор пункта в меню GRUB)
if EARLY_KEYS:
    time.sleep(EARLY_KEYS_WAIT)
    for step in json.loads(EARLY_KEYS):
        if "click" in step:
            print("EARLY CLICK:", step)
            click(step)
        else:
            print("EARLY KEYS:", step["keys"])
            send_keys(step["keys"])
        time.sleep(step.get("wait", 0.5))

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
                time.sleep(SLEEP_AFTER)
                break
        except FileNotFoundError:
            pass
    if proc.poll() is not None:
        print("QEMU завершился"); break

r = cmd(2, execute="screendump", arguments={"filename": SHOT})
print("screendump:", SHOT, r.get("return") is not None)

if KEYS:
    for step in json.loads(KEYS):
        if "click" in step:
            print("CLICK:", step)
            click(step)
        else:
            print("KEYS:", step["keys"])
            send_keys(step["keys"])
        time.sleep(step.get("wait", 3))
    if SHOT2:
        time.sleep(1)
        r2 = cmd(3, execute="screendump", arguments={"filename": SHOT2})
        print("screendump2:", SHOT2, r2.get("return") is not None)

proc.kill()

from PIL import Image
for s in (SHOT, SHOT2):
    if s and os.path.exists(s) and s.endswith(".ppm"):
        img = Image.open(s)
        png = s.replace(".ppm", ".png")
        img.save(png)
        print("PNG:", png, os.path.getsize(png))
print("marker_found =", marker_found)
