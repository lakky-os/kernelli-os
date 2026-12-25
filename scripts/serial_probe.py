#!/usr/bin/env python3
"""Интерактивный boot-тест: qemu + serial-консоль, логин и диагностика."""
import subprocess, sys, time, os, re

B = "/home/z/my-project/build"
MEDIA = sys.argv[1] if len(sys.argv) > 1 else "iso"
FW = sys.argv[2] if len(sys.argv) > 2 else "ovmf"

env = dict(os.environ)
env["LD_LIBRARY_PATH"] = (f"{B}/tools/qemu/usr/lib/x86_64-linux-gnu:"
                          f"{B}/tools/bin/usr/lib/x86_64-linux-gnu")
args = [f"{B}/tools/qemu/usr/bin/qemu-system-x86_64",
        "-machine", "pc", "-m", "2048", "-smp", "2", "-display", "none",
        "-monitor", "none", "-no-reboot",
        "-L", f"{B}/tools/qemu/usr/share/qemu",
        "-L", f"{B}/tools/qemu/usr/share/seabios",
        "-L", f"{B}/tools/qemu/usr/share/vgabios"]
if FW == "ovmf":
    os.makedirs(f"{B}/ovf", exist_ok=True)
    subprocess.run(["cp", f"{B}/tools/qemu/usr/share/OVMF/OVMF_CODE_4M.fd", f"{B}/ovf/CODE.fd"], check=True)
    subprocess.run(["cp", f"{B}/tools/qemu/usr/share/OVMF/OVMF_VARS_4M.fd", f"{B}/ovf/VARS.fd"], check=True)
    args += ["-drive", f"if=pflash,format=raw,readonly=on,file={B}/ovf/CODE.fd",
             "-drive", f"if=pflash,format=raw,file={B}/ovf/VARS.fd"]
if MEDIA == "iso":
    args += ["-cdrom", f"{B}/icelive.iso"]
else:
    args += ["-drive", f"file={B}/icelive.img,format=raw,if=ide"]
args += ["-serial", "stdio"]

proc = subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                        stderr=subprocess.DEVNULL, env=env)
buf = b""
t0 = time.time()

def read_until(patterns, timeout=420, quiet=False):
    """Ждёт любую из подстрок; возвращает найденную. pattern - байты."""
    global buf
    deadline = time.time() + timeout
    pat = [p.encode() if isinstance(p, str) else p for p in patterns]
    while time.time() < deadline:
        chunk = proc.stdout.read1(65536) if hasattr(proc.stdout, "read1") else proc.stdout.read(4096)
        if not chunk:
            time.sleep(0.2); continue
        buf += chunk
        if len(buf) > 400000:  # держим хвост
            buf = buf[-200000:]
        for p in pat:
            idx = buf.rfind(p)
            if idx >= 0:
                if not quiet:
                    tail = buf[max(0, idx-200):idx+len(p)+100].decode(errors="replace")
                    print(f"[{time.time()-t0:5.0f}s] найдено: {p!r}\n{tail}")
                return p
        if proc.poll() is not None:
            print("QEMU завершился"); break
    return None

def send(cmd, wait_for, timeout=120):
    proc.stdin.write((cmd + "\n").encode()); proc.stdin.flush()
    return read_until([wait_for], timeout=timeout, quiet=False)

print("=== жду загрузку до login: ===")
r = read_until(["icelive login:", "Скорлупа аварийного"], timeout=480)
if not r:
    print("=== login не найден; хвост: ===")
    print(buf[-3000:].decode(errors="replace"))
    proc.kill(); sys.exit(1)
if "Скорлупа".encode() in r:
    print("=== init упал в аварийный шелл ==="); proc.kill(); sys.exit(2)

print("=== логин user (serial) ===")
send("user", "$ ", timeout=90)
cmds = [
    ("sudo systemctl status userhome.service --no-pager -n 2 | head -8", "$"),
    ("ps aux | grep -E '[X]org|[i]cewm|[x]init' | head -5", "$"),
    ("sudo journalctl -b --no-pager | grep -iE 'startx|xinit|xorg|icewm|seat|X server' | tail -20", "$"),
    ("ls -la /home/user/ | head -8", "$"),
    ("sudo journalctl -b -u getty@tty1 --no-pager | tail -15", "$"),
    ("ls /dev/dri 2>&1; echo EXIT_DRI=$?", "$"),
]
for c, w in cmds:
    print(f"\n--- $ {c}")
    send(c, w, timeout=150)

print("\n=== полный хвост лога ===")
print(buf[-4000:].decode(errors="replace"))
proc.kill()
