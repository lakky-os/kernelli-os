#!/usr/bin/env python3
"""test_xmd_vga.py — E2E XMD Recovery через ПОЛЬЗОВАТЕЛЬСКИЙ путь:
GRUB (QMP keys) -> "XMD Recovery: Shell" -> меню XMD (VGA) -> Enter (Shell)
-> ввод команд (QMP) -> скриншоты как доказательство."""
import json, os, socket, subprocess, sys, time

B = "/home/z/my-project/build"
QMP = "/tmp/qmp.sock"
if os.path.exists(QMP):
    os.unlink(QMP)

env = dict(os.environ)
env["LD_LIBRARY_PATH"] = f"{B}/tools/qemu/usr/lib/x86_64-linux-gnu:{B}/tools/bin/usr/lib/x86_64-linux-gnu"
qemu = [f"{B}/tools/qemu/usr/bin/qemu-system-x86_64", "-machine", "pc", "-m", "2048",
        "-smp", "2", "-display", "none",
        "-L", f"{B}/tools/qemu/usr/share/qemu", "-L", f"{B}/tools/qemu/usr/share/seabios",
        "-L", f"{B}/tools/qemu/usr/share/vgabios",
        "-cdrom", f"{B}/icelive.iso", "-boot", "d", "-no-reboot",
        "-serial", "file:/tmp/xmdv.log",
        "-qmp", f"unix:{QMP},server,nowait"]
proc = subprocess.Popen(qemu, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL, env=env)
print("QEMU:", proc.pid)

for _ in range(100):
    if os.path.exists(QMP):
        break
    time.sleep(0.1)
s = socket.socket(socket.AF_UNIX); s.connect(QMP); f = s.makefile("rwb")
def rd():
    line = b""
    while True:
        c = f.read(1)
        if not c: return None
        line += c
        if line.endswith(b"\n"): return json.loads(line)
def cmd(cid, **kw):
    kw["id"] = cid; f.write((json.dumps(kw) + "\n").encode()); f.flush()
    while True:
        m = rd()
        if m is None or m.get("id") == cid: return m
rd(); cmd(1, execute="qmp_capabilities")

def key(seq, wait=0.5):
    cmd(10, execute="send-key", arguments={"keys": [{"type": "qcode", "data": k} for k in seq]})
    time.sleep(wait)

def type_cmd(text, wait=1.2):
    kmap = {" ": "spc", "\n": "ret", "-": "minus", ".": "dot", "/": "slash", "=": "equal"}
    for ch in text:
        k = kmap.get(ch, ch)
        cmd(11, execute="send-key", arguments={"keys": [{"type": "qcode", "data": k}]})
        time.sleep(0.05)
    key(["ret"], wait=wait)

def dump(name):
    cmd(12, execute="screendump", arguments={"filename": name})
    time.sleep(1)
    from PIL import Image
    Image.open(name).save(name.replace(".ppm", ".png"))
    print("dump:", name)

# --- GRUB: вниз вниз Enter = "XMD Recovery: Shell" ---
time.sleep(3.5)
key(["down"]); key(["down"]); key(["ret"], wait=1)
print("выбран XMD Recovery: Shell; жду меню XMD (VGA)...")
time.sleep(75)
dump("/tmp/xmd1_menu.ppm")

# --- меню: Enter = Shell ---
key(["ret"], wait=4)
dump("/tmp/xmd2_shell.ppm")

# --- команды в recovery shell ---
type_cmd("xmd-info")
dump("/tmp/xmd3_info.ppm")
type_cmd("which e2fsck fsck.vfat")
dump("/tmp/xmd4_fsck.ppm")
type_cmd("cat /etc/os-release")
dump("/tmp/xmd5_os.ppm")

proc.kill()
print("готово")
