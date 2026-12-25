#!/usr/bin/env python3
"""patch_pulse.py — переводит конфиг install_xmd_config.sh на системный PulseAudio."""
p = "/home/z/my-project/scripts/install_xmd_config.sh"
s = open(p, encoding="utf-8").read()
orig = s

# 1) pulse + pulse-access пользователи/группы
s = s.replace("""grep -qs '^polkitd:' "$R/etc/passwd" || {
  echo 'polkitd:x:101:101::/run/polkitd:/usr/sbin/nologin' >> "$R/etc/passwd"
  grep -qs '^polkitd:' "$R/etc/group" || echo 'polkitd:x:101:' >> "$R/etc/group"
}""", """grep -qs '^polkitd:' "$R/etc/passwd" || {
  echo 'polkitd:x:101:101::/run/polkitd:/usr/sbin/nologin' >> "$R/etc/passwd"
  grep -qs '^polkitd:' "$R/etc/group" || echo 'polkitd:x:101:' >> "$R/etc/group"
}
# PulseAudio в системном режиме: пользователь pulse + группа pulse-access
grep -qs '^pulse:' "$R/etc/passwd" || {
  echo 'pulse:x:102:102::/var/lib/pulse:/usr/sbin/nologin' >> "$R/etc/passwd"
  grep -qs '^pulse:' "$R/etc/group" || echo 'pulse:x:102:' >> "$R/etc/group"
}
grep -qs '^pulse-access:' "$R/etc/group" || echo 'pulse-access:x:103:' >> "$R/etc/group"
for g in audio pulse-access; do
  grep -qs "^$g:" "$R/etc/group" && sed -i "s/^$g:\\([^:]*\\):\\([^:]*\\):$/$g:\\1:\\2:root,user,pulse/" "$R/etc/group"
done""", 1)

# 2) system.pa + client.conf (вставка перед resolv.conf)
s = s.replace("""# resolv.conf — обычный файл с резервными DNS; NM перезапишет его по DHCP""",
"""# ---------- 17b. PulseAudio: системный режим (звук для root-сессии и user-приложений) ----------
mkdir -p "$R/var/lib/pulse" "$R/var/run/pulse" "$R/etc/pulse"
cat > "$R/etc/pulse/system.pa" <<'PAPA'
#!/usr/bin/pulseaudio -nF
# Kernelli OS: PulseAudio в системном режиме (live-система, X-сессия root)
load-module module-udev-detect
load-module module-native-protocol-unix auth-anonymous=1 socket=/var/run/pulse/native
load-module module-always-sink
PAPA
cat > "$R/etc/pulse/client.conf" <<'PAPA'
# Все клиенты (Firefox/VLC/pavucontrol/paplay) подключаются к системному серверу
default-server = unix:/var/run/pulse/native
autospawn = no
PAPA
chown -R 102:102 "$R/var/lib/pulse" 2>/dev/null || true

# resolv.conf — обычный файл с резервными DNS; NM перезапишет его по DHCP""", 1)

# 3) xinitrc root: системный pulse
s = s.replace("""# PulseAudio — звуковая служба (настройка — pavucontrol в меню «Мультимедиа»)
( sleep 1; pulseaudio --start --exit-idle-time=-1 >/tmp/pulse.log 2>&1 ) &""",
"""# PulseAudio в системном режиме (сокет /var/run/pulse/native для всех пользователей)
mkdir -p /var/run/pulse /run/user/1000; chmod 755 /var/run/pulse; chown 1000:1000 /run/user/1000 2>/dev/null
( sleep 1; pulseaudio --system --daemonize >/tmp/pulse.log 2>&1 ) &""", 1)

# 4) xinitrc user: системный pulse
s = s.replace("""( sleep 1; pulseaudio --start --exit-idle-time=-1 >/tmp/pulse.log 2>&1 ) &
( sleep 3; nm-applet >/tmp/nm-applet.log 2>&1 ) &
pcmanfm --desktop --profile default >/tmp/pcmanfm.log 2>&1 &""",
"""( sleep 1; mkdir -p /var/run/pulse /run/user/1000; chmod 755 /var/run/pulse; pulseaudio --system --daemonize >/tmp/pulse.log 2>&1 ) &
( sleep 3; nm-applet >/tmp/nm-applet.log 2>&1 ) &
pcmanfm --desktop --profile default >/tmp/pcmanfm.log 2>&1 &""", 1)

# 5) xmd-vlc: без PULSE_SERVER
s = s.replace("exec su user -c 'exec env XDG_RUNTIME_DIR=/run/user/1000 PULSE_SERVER=unix:/run/user/0/pulse/native DISPLAY=:0 vlc \"$@\"' xmd-vlc \"$@\"",
              "exec su user -c 'exec env XDG_RUNTIME_DIR=/run/user/1000 DISPLAY=:0 vlc \"$@\"' xmd-vlc \"$@\"", 1)

open(p, "w", encoding="utf-8").write(s)
print("изменений:", 0 if s == orig else "да")
for probe in ("system-mode PulseAudio", "pulseaudio --system --daemonize",
              "auth-anonymous=1", "default-server = unix:/var/run/pulse/native"):
    print(("OK  " if probe in s else "НЕТ "), probe)
