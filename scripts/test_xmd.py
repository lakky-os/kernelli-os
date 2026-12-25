#!/usr/bin/env python3
"""test_xmd.py — E2E-проверка XMD Recovery (Kernelli OS):
GRUB -> "XMD Recovery: Shell" -> serial: autologin root -> xmd-boot-menu
-> Shell -> xmd-info / xmd-help / os-release / наличие e2fsck+fsck.vfat.
"""
import json, os, socket, subprocess, sys, time

B = "/home/z/my-project/build"
LOG = "/tmp/xmd-serial-all.log"
SECSOCK = "/tmp/xmdser.sock"
QMP = "/tmp/qmp.sock"

for p in (SECSOCK, QMP, LOG):
    if os.path.exists(p):
        os.unlink(p)

env = dict(os.environ)
env["LD_LIBRARY_PATH"] = f"{B}/tools/qemu/usr/lib/x86_64-linux-gnu:{B}/tools/bin/usr/lib/x86_64-linux-gnu"
qemu = [f"{B}/tools/qemu/usr/bin/qemu-system-x86_64", "-machine", "pc", "-m", "2048",
        "-smp", "2", "-display", "none",
        "-L", f"{B}/tools/qemu/usr/share/qemu", "-L", f"{B}/tools/qemu/usr/share/seabios",
        "-L", f"{B}/tools/qemu/usr/share/vgabios",
        "-cdrom", f"{B}/icelive.iso", "-boot", "d", "-no-reboot",
        "-chardev", f"socket,id=ser0,path={SECSOCK},server=on,wait=off,logfile={LOG}",
        "-serial", "chardev:ser0",
        "-qmp", f"unix:{QMP},server,nowait"]
proc = subprocess.Popen(qemu, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL, env=env)
print("QEMU:", proc.pid)

# --- QMP connect ---
for _ in range(100):
    if os.path.exists(QMP):
        break
    time.sleep(0.1)
qs = socket.socket(socket.AF_UNIX); qs.connect(QMP); qf = qs.makefile("rwb")
def qread():
    line = b""
    while True:
        c = qf.read(1)
        if not c: return None
        line += c
        if line.endswith(b"\n"): return json.loads(line)
def qcmd(cid, **kw):
    kw["id"] = cid; qf.write((json.dumps(kw) + "\n").encode()); qf.flush()
    while True:
        m = qread()
        if m is None or m.get("id") == cid: return m
qread(); qcmd(1, execute="qmp_capabilities")

# --- serial connect ---
sf = None
for _ in range(100):
    try:
        ss = socket.socket(socket.AF_UNIX); ss.connect(SECSOCK)
        sf = ss.makefile("rwb", buffering=0)
        break
    except (FileNotFoundError, ConnectionRefusedError):
        time.sleep(0.2)
print("serial подключён")

def sread_until(tokens, timeout):
    """читать из serial, искать любой из tokens; печатает поток."""
    end = time.time() + timeout
    buf = b""
    while time.time() < end:
        try:
            chunk = sf.read1(4096)
        except Exception:
            chunk = None
        if chunk:
            buf += chunk
            sys.stdout.write(chunk.decode("utf-8", "replace"))
            sys.stdout.flush()
            for t in tokens:
                if t.encode() in buf:
                    return t, buf
        else:
            time.sleep(0.2)
        if proc.poll() is not None:
            return None, buf
    return None, buf

def ssend(text):
    sf.write(text.encode()); sf.flush()

# --- GRUB: вниз, вниз, Enter (пункт 3 "XMD Recovery: Shell") ---
time.sleep(3.5)
for keys in (["down"], ["down"], ["ret"]):
    qcmd(10, execute="send-key", arguments={"keys": [{"type": "qcode", "data": k} for k in keys]})
    time.sleep(0.4)
print("\n=== GRUB: выбран XMD Recovery: Shell, жду меню XMD ===")

r, buf = sread_until(["XMD_MENU_READY"], 300)
if r is None:
    print("\n!! XMD_MENU_READY не найден"); proc.kill(); sys.exit(1)

# --- меню: Enter = "Shell (командная строка)" ---
time.sleep(1.5)
ssend("\n")
print("\n=== выбран Shell, жду приглашение ===")
r, buf = sread_until(["xmd-recovery:", "xmd@kernelli", "xmd-fix"], 120)
shell_ok = r is not None

# --- команды в shell ---
checks = {}
def run_and_check(label, cmd, tokens, timeout=90):
    ssend(cmd + "\n")
    t, _ = sread_until(tokens, timeout)
    checks[label] = t
    print(f"\n[{label}] -> {'OK: ' + t if t else '!! НЕ НАЙДЕНО: ' + str(tokens)}")

run_and_check("xmd-info", "xmd-info", ["XMD ROOT (Kernelli OS"])
run_and_check("os-release", "cat /etc/os-release", ["PRETTY_NAME=\"Kernelli OS 1.0 (XMD Recovery)\""])
run_and_check("hostname", "hostname", ["kernelli"])
run_and_check("fsck-tools", "which e2fsck fsck.vfat", ["e2fsck"])
run_and_check("xmd-help", "xmd-help", ["исправление", "xmd-fix"])
run_and_check("lsblk", "lsblk -d -o NAME,SIZE", ["NAME"])

print("\n================= РЕЗЮМЕ =================")
ok = 0
for k, v in checks.items():
    print(f"  {k:12s} {'OK' if v else 'FAIL'}")
    ok += 1 if v else 0
print(f"shell-баннер: {'OK' if shell_ok else 'FAIL'}")
print(f"итого: {ok}/{len(checks)} + shell")
proc.kill()
sys.exit(0 if (shell_ok and ok == len(checks)) else 1)
