#!/usr/bin/env python3
"""update_readme.py — вставляет секцию 1.4.2 (исправление звука) и обновляет sha256."""
import hashlib, re, sys

p = "/tmp/my-project/download/Kernelli-OS-1.4-README.txt"
s = open(p, encoding="utf-8").read()

SEC = """ЧТО НОВОГО В 1.4.2 — ИСПРАВЛЕНИЕ ЗВУКА (исправление: «звука нет нигде,
  только писк xterm»)
  • ПРИЧИНА 1: пользователь pulse не состоял в группе audio — системный
    PulseAudio не мог открыть /dev/snd и создавал только null-sink: звук
    «воспроизводился» в никуда. Теперь audio:x:29:root,user,pulse.
  • ПРИЧИНА 2: PA стартовал раньше, чем привязывалась звуковая карта —
    udev-monitor PA падал («Failed to get udev device object from monitor»)
    и карта никогда не добавлялась. Новая служба xmd-audio.service стартует
    строго ПОСЛЕ sound.target (карта привязана) и делает alsactl init 0 —
    миксеры реальных карт размучиваются.
  • СТРАХОВКА: если через 6/16 с после старта реального sink'а нет
    (поздняя SOF/USB-карта на ноутбуке), автоматически догружается
    module-detect — перечисление карт напрямую через ALSA, без udev.
  • system.pa: tsched=0 (стабильнее на реальных ноутбуках) и
    module-switch-on-port-available (авто-переключение наушники/колонки).
  • ПРОВЕРКА end-to-end в QEMU: sink alsa_output.0.analog-stereo появился,
    paplay голоса «Front Center» дошёл до HDA-устройства (запись аудио
    QEMU — пик 46% от полной шкалы). Диагностика: пункт GRUB
    «Диагностика: звук, сеть, приложения» или команда xmd-media-diag.
  • Заодно: восстановлен обрезанный deb-кеш сборки (+187 пакетов: Firefox,
    VLC, PulseAudio-утилиты, NetworkManager, pavucontrol, mousepad и др.),
    dpkg-статус в образе регенерирован корректно (841 пакет).

"""

anchor = "ЧТО НОВОГО В 1.4.1"
s = s.replace(anchor, SEC + anchor, 1)

def sha(fn):
    h = hashlib.sha256()
    with open(fn, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 22), b""):
            h.update(chunk)
    return h.hexdigest()

iso = sha("/tmp/my-project/build/icelive.iso")
img = sha("/tmp/my-project/build/icelive.img")
s = re.sub(r"sha256 \(сборка [^\n]*\n[^\n]*\n[^\n]*\n",
           f"sha256 (сборка 2026-12-25, 1.4.2 — русифицированная + исправление звука):\n"
           f"{iso}  icelive.iso\n{img}  icelive.img\n", s)
open(p, "w", encoding="utf-8").write(s)
print("README обновлён:")
print(iso, "icelive.iso")
print(img, "icelive.img")
