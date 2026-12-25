#!/usr/bin/env python3
"""patch_tree_audio.py — pulse ждёт звуковую карту + диагностике не мешает локаль."""
import sys

T = sys.argv[1] if len(sys.argv) > 1 else "/tmp/tree"

# 1) xinitrc: pulse стартует после появления /dev/snd/controlC0 (до 20с)
old = "( sleep 1; pulseaudio --system --daemonize >/tmp/pulse.log 2>&1 ) &"
new = ("( sleep 1; n=0; while [ ! -e /dev/snd/controlC0 ] && [ $n -lt 20 ]; do sleep 1; n=$((n+1)); done; "
       "pulseaudio --system --daemonize >/tmp/pulse.log 2>&1 ) &")
for f in (f"{T}/root/.xinitrc", f"{T}/home/user/.xinitrc"):
    s = open(f).read()
    if old in s:
        open(f, "w").write(s.replace(old, new))
        print(f"xinitrc: {f} — ожидание карты")
    else:
        assert "pulseaudio --system --daemonize" in s, f"{f}: нет строки pulse"

# 2) xmd-media-diag: независимый от локали тест PulseAudio
d = f"{T}/usr/local/bin/xmd-media-diag"
s = open(d).read()
old2 = '''echo "-- PulseAudio --"
pactl info 2>&1 | grep -E 'Server Name|Default Sink' || echo "pactl: нет связи"
pactl list short sinks 2>&1 | head -4'''
new2 = '''echo "-- PulseAudio --"
pactl info >/dev/null 2>&1 && echo "pactl: связь есть" || echo "pactl: нет связи"
pactl list short sinks 2>&1 | head -4
pactl list short sinks 2>/dev/null | grep -q alsa_output && echo "PULSE-ALSA-SINK: OK" || echo "PULSE: только null-sink"'''
assert old2 in s, "diag: блок PulseAudio не найден"
open(d, "w").write(s.replace(old2, new2))
print("diag: локаль-независимый тест")

# 3) os-release symlink точно на месте
os_link = f"{T}/etc/os-release"
import os as _os
if not _os.path.islink(os_link):
    if _os.path.exists(os_link):
        _os.remove(os_link)
    _os.symlink("../usr/lib/os-release", os_link)
    print("os-release: symlink восстановлен")
else:
    print("os-release: symlink OK")
