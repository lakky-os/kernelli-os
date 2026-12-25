#!/usr/bin/env python3
"""patch_tree_final.py — финальные патчи дерева rootfs (устойчивые к повтору):
audio-группа для pulse + системный PulseAudio + xmd-vlc + xinitrc + vlcrc."""
import re, os, sys

T = sys.argv[1] if len(sys.argv) > 1 else "/tmp/tree"

# 1) группы: pulse -> audio (метод: перезаписываем список членов целиком)
gr = open(f"{T}/etc/group").read()
gr = re.sub(r'^(audio:[^:]*:[0-9]+):.*$', r'\1:root,user,pulse', gr, flags=re.M)
if '\npulse:' not in gr:
    gr += 'pulse:x:102:\n'
if '\npulse-access:' not in gr:
    gr += 'pulse-access:x:103:root,user,pulse\n'
open(f"{T}/etc/group", "w").write(gr)

gs_path = f"{T}/etc/gshadow"
if os.path.exists(gs_path):
    gs = open(gs_path).read()
    gs = re.sub(r'^(audio:[^:]*):[^:]*:[^:]*:.*$', r'\1:*::', gs, flags=re.M)
    open(gs_path, "w").write(gs)

pw = open(f"{T}/etc/passwd").read()
if '\npulse:' not in pw:
    pw += 'pulse:x:102:102::/var/lib/pulse:/usr/sbin/nologin\n'
    open(f"{T}/etc/passwd", "w").write(pw)

# 2) PulseAudio: системный режим
os.makedirs(f"{T}/etc/pulse", exist_ok=True)
open(f"{T}/etc/pulse/system.pa", "w").write(
"""#!/usr/bin/pulseaudio -nF
# Kernelli OS: PulseAudio в системном режиме (live-система, X-сессия root)
load-module module-udev-detect
load-module module-native-protocol-unix auth-anonymous=1 socket=/var/run/pulse/native
load-module module-always-sink
""")
open(f"{T}/etc/pulse/client.conf", "w").write(
"""# Все клиенты (Firefox/VLC/pavucontrol/paplay) подключаются к системному серверу
default-server = unix:/var/run/pulse/native
autospawn = no
""")

# 3) xmd-vlc
os.makedirs(f"{T}/usr/local/bin", exist_ok=True)
open(f"{T}/usr/local/bin/xmd-vlc", "w").write(
"""#!/bin/sh
# VLC под root запрещён самим VLC — стартуем от 'user'.
# Звук: /etc/pulse/client.conf ведёт всех клиентов на системный сокет.
exec su user -c 'exec env XDG_RUNTIME_DIR=/run/user/1000 DISPLAY=:0 vlc "$@"' xmd-vlc "$@"
""")
os.chmod(f"{T}/usr/local/bin/xmd-vlc", 0o755)

# 4) xinitrc (root+user): системный pulse (если ещё не патчен)
old = "( sleep 1; pulseaudio --start --exit-idle-time=-1 >/tmp/pulse.log 2>&1 ) &"
new = ("mkdir -p /var/run/pulse /run/user/1000; chmod 755 /var/run/pulse; chown 1000:1000 /run/user/1000 2>/dev/null\n"
       "( sleep 1; pulseaudio --system --daemonize >/tmp/pulse.log 2>&1 ) &")
for f in (f"{T}/root/.xinitrc", f"{T}/home/user/.xinitrc"):
    s = open(f).read()
    if old in s:
        s = s.replace(old, new)
        open(f, "w").write(s)
    elif "pulseaudio --system --daemonize" not in s:
        s = s.replace("( sleep 3; nm-applet", new + "\n( sleep 3; nm-applet", 1)
        open(f, "w").write(s)

# 5) vlcrc без диалога приватности
for h in ("root", "home/user"):
    os.makedirs(f"{T}/{h}/.config/vlc", exist_ok=True)
    open(f"{T}/{h}/.config/vlc/vlcrc", "w").write(
"[qt]\nqt-privacy-ask=0\nqt-updates-notif=0\n[core]\nmetadata-network-access=0\n")
os.system(f"chown -R 1000:1000 {T}/home/user 2>/dev/null")

# контроль
gr2 = open(f"{T}/etc/group").read()
print("audio:", [l for l in gr2.splitlines() if l.startswith("audio:")])
print("pulse-access:", [l for l in gr2.splitlines() if l.startswith("pulse-access:")])
print("xinitrc system pulse:", "pulseaudio --system --daemonize" in open(f"{T}/root/.xinitrc").read())
