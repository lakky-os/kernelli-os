#!/usr/bin/env python3
"""shot4.py — скриншоты новой сборки через QMP: grub, desktop, xmd-services (реальный XMD GUI), jgmenu.
Использование: python3 shot4.py <имя-этапа> <задержка-сек> [qmp-путь]"""
import json, os, socket, subprocess, sys, time

STAGE = sys.argv[1]
DELAY = int(sys.argv[2])
SOCK = sys.argv[3] if len(sys.argv) > 3 else "/tmp/qmp-icelive.sock"
OUT = f"/home/z/my-project/build/shots/white/{STAGE}.ppm"

class QMP:
    def __init__(self, path):
        self.s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.s.connect(path)
        self.f = self.s.makefile("rw")
        json.loads(self.f.readline())  # greeting
        self.cmd({"execute": "qmp_capabilities"})
    def cmd(self, obj):
        self.f.write(json.dumps(obj) + "\n")
        self.f.flush()
        while True:
            line = json.loads(self.f.readline())
            if "return" in line or "error" in line:
                return line
    def screendump(self, path):
        r = self.cmd({"execute": "screendump", "arguments": {"filename": path}})
        return r
    def sendkey(self, keys):
        # human monitor понимает комбо: sendkey alt-m
        return self.cmd({"execute": "human-monitor-command",
                         "arguments": {"command-line": f"sendkey {keys}"}})
    def type_text(self, text):
        for ch in text:
            k = {" ": "spc", "-": "minus", ".": "dot", "/": "slash"}.get(ch, ch)
            self.sendkey(k)
            time.sleep(0.06)

if STAGE == "desktop":
    time.sleep(DELAY)
    q = QMP(SOCK)
    q.screendump(OUT)
elif STAGE == "services":
    time.sleep(DELAY)
    q = QMP(SOCK)
    q.sendkey("alt-s")          # openbox A-s -> xmd-services
    time.sleep(6)
    q.screendump(OUT)
elif STAGE == "jgmenu":
    time.sleep(DELAY)
    q = QMP(SOCK)
    q.sendkey("alt-m")          # openbox A-m -> xmd-menu (jgmenu)
    time.sleep(3)
    q.screendump(OUT)
elif STAGE == "panic":
    # на GRUB-меню: два down (пункт 2) + enter
    time.sleep(DELAY)
    q = QMP(SOCK)
    q.sendkey("down"); time.sleep(0.3); q.sendkey("down"); time.sleep(0.3)
    q.sendkey("enter")
elif STAGE == "panicshot":
    time.sleep(DELAY)
    q = QMP(SOCK)
    q.screendump(OUT)
else:
    sys.exit(f"неизвестный этап {STAGE}")

print("снимок:", OUT, os.path.getsize(OUT), "байт")
