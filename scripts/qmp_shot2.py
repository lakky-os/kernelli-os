#!/usr/bin/env python3
"""QEMU + QMP: гибкий boot-тест: маркеры, sendkey-сценарий, screendump в заданные моменты.
env: MEDIA=iso|img  FW=ovmf|bios  SCRIPT="shot@3.5:png1 | key f9 | sleep 2 | shot ... | marker X" """
import json, os, socket, subprocess, sys, time

B = "/home/z/my-project/build"
MEDIA = os.environ.get("MEDIA", "iso")
FW = os.environ.get("FW", "ovmf")
SCRIPT = os.environ.get("SCRIPT", "")
LOG = os.environ.get("LOG", "/tmp/qemu-serial.log")
EXTRA_CMDLINE = os.environ.get("EXTRA", "")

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
if MEDIA == "iso":
    qemu += ["-cdrom", f"{B}/icelive.iso"]
else:
    qemu += ["-drive", f"file={B}/icelive.img,format=raw,if=ide"]
qemu += [
         "-serial", "unix:/tmp/serial2.sock,server,nowait", "-qmp", "unix:/tmp/qmp2.sock,server,nowait"]

for f in ("/tmp/qmp2.sock", "/tmp/serial2.sock", LOG):
    if os.path.exists(f):
        os.unlink(f)
open(LOG, "wb").close()

import threading
SERLOG = open(LOG, "ab", buffering=0)

S2 = None

def serial_reader():
    global S2
    S2 = socket.socket(socket.AF_UNIX)
    for _ in range(200):
        try:
            S2.connect("/tmp/serial2.sock")
            break
        except OSError:
            time.sleep(0.1)
    while True:
        try:
            data = S2.recv(4096)
        except OSError:
            break
        if not data:
            break
        SERLOG.write(data)

t0_thread = threading.Thread(target=serial_reader, daemon=True)
t0_thread.start()

def serial_send(cmd_str):
    if S2 is None:
        time.sleep(2)
    try:
        S2.sendall((cmd_str + "\n").encode())
    except OSError as e:
        print("serial_send ошибка:", e)
    time.sleep(0.2)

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

QCODES = {"f9": "f9", "esc": "esc", "ret": "ret", "enter": "ret", "spc": "spc",
          "down": "down", "up": "up", "left": "left", "right": "right"}

def sendkey(k):
    q = QCODES.get(k, k)
    cmd(9, execute="send-key", arguments={"keys": [{"type": "qcode", "data": q}]})

def sendcombo(keys_str):
    ks = [{"type": "qcode", "data": QCODES.get(k, k)} for k in keys_str.split("+")]
    cmd(9, execute="send-key", arguments={"keys": ks})

def mouse_move(px, py):
    """px, py — проценты; движение rel от центра (xset m 1 1 => 1:1)"""
    tx, ty = px / 100 * 1280, py / 100 * 800
    dx, dy = int(tx - 640), int(ty - 400)
    steps = max(1, max(abs(dx), abs(dy)) // 60)
    sx, sy = abs(dx) // steps or 1, abs(dy) // steps or 1
    for _ in range(steps):
        evs = []
        if dx: evs.append({"type": "rel", "data": {"axis": "x", "value": sx if dx > 0 else -sx}})
        if dy: evs.append({"type": "rel", "data": {"axis": "y", "value": sy if dy > 0 else -sy}})
        cmd(9, execute="input-send-event", arguments={"events": evs})
        time.sleep(0.02)

def mouse_btn(button, down):
    cmd(9, execute="input-send-event", arguments={"events": [
        {"type": "btn", "data": {"down": down, "button": button}}]})

def mouse_click(button, px, py):
    mouse_move(px, py)
    time.sleep(0.25)
    mouse_btn(button, True)
    time.sleep(0.12)
    mouse_btn(button, False)
    time.sleep(0.15)
    mouse_move(50, 40)  # вернуть курсор в центр (база для следующего move)

def screendump(png):
    ppm = "/tmp/shot_tmp.ppm"
    cmd(8, execute="screendump", arguments={"filename": ppm})
    from PIL import Image
    Image.open(ppm).save(png)
    print("shot:", png, os.path.getsize(png))

def wait_marker(marker, timeout=540):
    deadline = time.time() + timeout
    while time.time() < deadline:
        try:
            if marker.encode() in open(LOG, "rb").read():
                print("маркер:", marker)
                return True
        except FileNotFoundError:
            pass
        if proc.poll() is not None:
            print("QEMU завершился"); return False
        time.sleep(1)
    print("МАРКЕР НЕ ДОЖДАЛИСЬ:", marker)
    return False

def serial_wait_marker(marker, timeout=300):
    deadline = time.time() + timeout
    while time.time() < deadline:
        try:
            if marker.encode() in open(LOG, "rb").read():
                print("маркер:", marker)
                return True
        except FileNotFoundError:
            pass
        if proc.poll() is not None:
            print("QEMU завершился"); return False
        time.sleep(1)
    print("МАРКЕР НЕ ДОЖДАЛИСЬ:", marker)
    return False

t0 = time.time()
steps = [s.strip() for s in SCRIPT.split("|") if s.strip()]
for step in steps:
    if step.startswith("shot@"):
        at, png = step[5:].split(",")
        wait = float(at) - (time.time() - t0)
        if wait > 0: time.sleep(wait)
        screendump(png)
    elif step.startswith("key "):
        sendkey(step[4:].strip())
    elif step.startswith("combo "):
        sendcombo(step[6:].strip())
    elif step.startswith("type "):
        for ch in step[5:].strip():
            code = "minus" if ch == "-" else ch
            cmd(9, execute="send-key", arguments={"keys": [{"type": "qcode", "data": code}]})
            time.sleep(0.12)
        sendkey("ret")
    elif step.startswith("sh "):
        serial_send(step[3:].strip())
        time.sleep(1.5)
    elif step.startswith("shmarker "):
        c, m = step[9:].split(",", 1)
        serial_send(c.strip())
        serial_wait_marker(m.strip(), timeout=60)
    elif step.startswith("mouse "):
        px, py = step[6:].split(","); mouse_move(float(px), float(py))
    elif step.startswith("lclick "):
        px, py = step[7:].split(","); mouse_click("left", float(px), float(py))
    elif step.startswith("rclick "):
        px, py = step[8:].split(","); mouse_click("right", float(px), float(py))
    elif step.startswith("sleep "):
        time.sleep(float(step[6:]))
    elif step.startswith("marker "):
        wait_marker(step[7:].strip())

proc.kill()
print("=== тест завершён ===")
