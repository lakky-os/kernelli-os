#!/usr/bin/env python3
"""Отладка левого клика QMP: move -> down -> shot -> up -> shot."""
import json, os, socket, subprocess, sys, time

B = "/home/z/my-project/build"
env = dict(os.environ)
env["LD_LIBRARY_PATH"] = f"{B}/tools/qemu/usr/lib/x86_64-linux-gnu:{B}/tools/bin/usr/lib/x86_64-linux-gnu"
qemu = [f"{B}/tools/qemu/usr/bin/qemu-system-x86_64",
        "-machine", "pc", "-m", "2048", "-smp", "2", "-display", "none",
        "-L", f"{B}/tools/qemu/usr/share/qemu",
        "-L", f"{B}/tools/qemu/usr/share/seabios",
        "-L", f"{B}/tools/qemu/usr/share/vgabios",
        "-cdrom", f"{B}/icelive.iso",
        
        "-serial", "null", "-qmp", "unix:/tmp/qmpdbg.sock,server,nowait"]
for f in ("/tmp/qmpdbg.sock",):
    if os.path.exists(f): os.unlink(f)
proc = subprocess.Popen(qemu, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL, env=env)
for _ in range(100):
    if os.path.exists("/tmp/qmpdbg.sock"): break
    time.sleep(0.1)
sock = socket.socket(socket.AF_UNIX); sock.connect("/tmp/qmpdbg.sock")
f = sock.makefile("rwb")

def readmsg():
    line = b""
    while True:
        c = f.read(1)
        if not c: return None
        line += c
        if line.endswith(b"\n"): return json.loads(line)

def cmd(cid, **kw):
    kw["id"] = cid
    f.write((json.dumps(kw) + "\n").encode()); f.flush()
    while True:
        m = readmsg()
        if m is None: return None
        if m.get("id") == cid: return m

readmsg()
cmd(1, execute="qmp_capabilities")
print("QMP ok")

def ev(events):
    return cmd(9, execute="input-send-event", arguments={"events": events})

def shot(png):
    cmd(8, execute="screendump", arguments={"filename": "/tmp/dbg.ppm"})
    from PIL import Image
    Image.open("/tmp/dbg.ppm").save(png)

def move_rel(dx, dy, steps=12):
    """относительное движение через HMP mouse_move (counts)"""
    sx = abs(dx) // steps or 1; sy = abs(dy) // steps or 1
    for _ in range(steps):
        sxv = sx if dx > 0 else -sx
        syv = sy if dy > 0 else -sy
        cmd(9, execute="human-monitor-i",
            arguments={"command-line": f"mouse_move {sxv} {syv}"})
        time.sleep(0.02)

def move(px, py):
    # грубое абсолютное позиционирование через rel-шаги от известной позиции (центр)
    cur_x, cur_y = 640, 400  # X всегда стартует из центра
    move_rel(px / 100 * 1280 - cur_x, py / 100 * 800 - cur_y)

# ждём рабочий стол (~100 с после старта; грубо)
time.sleep(105)
shot("/tmp/render/dbg0-boot.png")
# курсор в центре (640,400): двигаем к трей-кнопке (10,10)
move_rel(-630, -390)
time.sleep(0.6)
shot("/tmp/render/dbg1-moved.png")
ev([{"type": "btn", "data": {"down": True, "button": "left"}}])
time.sleep(0.4)
ev([{"type": "btn", "data": {"down": False, "button": "left"}}])
time.sleep(2.5)
shot("/tmp/render/dbg1-tray.png")
proc.kill()
print("done")
