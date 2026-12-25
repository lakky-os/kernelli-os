#!/usr/bin/env python3
"""Упаковка icelive.iso + icelive.img + скриншоты в download/icelive.zip (+README с sha256)."""
import zipfile, os, hashlib

B = "/home/z/my-project/build"
DL = "/home/z/my-project/download"
OUT = f"{DL}/icelive.zip"
os.makedirs(DL, exist_ok=True)

def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()

readme = """Kernelli OS 1.4 — live-система X11: Openbox + tint2 + jgmenu + XMD recovery
================================================================================
(базируется на Debian 13 trixie; система называет себя Kernelli OS)

ЧТО НОВОГО В 1.4 (ЗВУК, ВИДЕО, ИНТЕРНЕТ, FIREFOX, РЕДАКТОР)
  • ЗВУК: PulseAudio — звук в Firefox/VLC/системе сразу после загрузки
    (микшер громкости pavucontrol — меню «Мультимедиа»; ALSA громкость
    поднимается автоматически). Прошивки SOF для современных ноутбуков.
  • ВИДЕО: VLC — проигрывание видео и музыки практически любых форматов
    (H.264/H.265/MP3/FLAC/MKV/AVI…), меню «Мультимедиа».
  • ИНТЕРНЕТ: NetworkManager вместо systemd-networkd — Ethernet и Wi-Fi
    настраиваются сами; апплет в трее панели (щелчок по значку сети — выбор
    подключения/точки доступа). Wi-Fi-прошивки: Intel (iwlwifi), Realtek,
    Atheros, Broadcom. DNS через NM, резервные серверы 1.1.1.1/8.8.8.8.
  • FIREFOX ESR — полноценный браузер с русским интерфейсом (меню «Интернет»,
    Ctrl+L — адресная строка). Surf и NetSurf оставлены как лёгкая альтернатива.
  • ТЕКСТОВЫЙ РЕДАКТОР — Mousepad (GUI, «Пользовательские»), nano — в терминале.
  • GRUB: новый пункт «Диагностика: звук, сеть, приложения» (xmd-media-diag:
    aplay/pactl/paplay, версии приложений, nmcli, DNS, HTTP).
  • curl, xdg-utils, dbus-сессия, D-Bus-политики NM, полkit.

ЧТО НОВОГО В 1.3 (БРЕНДИНГ + XMD RECOVERY SHELL)
  • ИМЯ СИСТЕМЫ: ОС называет себя Kernelli OS 1.0, а не Debian:
    /etc/os-release (NAME/ID=kernelli/PRETTY_NAME), lsb-release, motd,
    /etc/issue, вендор dpkg (origins/kernelli + origins/default), hostname
    «kernelli» (в приглашении user@kernelli), GRUB-меню «Запуск Kernelli OS».
    Базовые пакеты Debian сохранены (ID_LIKE=debian, /etc/debian_version).
  • XMD RECOVERY v2 (раздел XMDROOT в .img и live/xmd.squashfs в .iso):
    - НОРМАЛЬНЫЙ SHELL: bash с приветствием, подсказкой команд и цветным
      промптом xmd-recovery:/>
    - ИСПРАВЛЕНИЕ ОШИБОК: xmd-fix умеет РЕАЛЬНО чинить — fsck -fy для ext2/3/4
      и fsck.vfat для FAT32 на неподключённых разделах, сброс флага recovery
      (\\boot\\xmd.flag), просмотр журналов. В СТАРОМ recovery не было даже
      e2fsck — проверить/починить ФС было невозможно.
    - Меню XMD: Shell / Проверка и исправление ошибок (fsck) / Журналы
      загрузки / Графика VESA (Openbox + панель XMD) / Язык RU/EN / Перезагрузка.
    - xmd-logs (dmesg + journalctl + неудавшиеся службы), xmd-help.
    - recovery собран ЗАНОВО из текущего rootfs (наследует все исправления),
      обрезан до 324M (без WebKit/Python/доков/лишних локалей).
  • Служба zram и все подписи сервисов — «Kernelli OS».

ЧТО НОВОГО В 1.2 (УПРАВЛЕНИЕ ОКНАМИ)
  • rc.xml Openbox — эталонный из пакета: перетаскивание за заголовок,
    кнопки [_][□][✕], двойной клик — максимизация, resize за рамки/углы,
    Alt+drag, client-menu, Alt+Tab. Проверено в QEMU: окно перетаскивается
    мышью точно на вектор драга и закрывается Alt+F4/кнопкой ✕.

ЧТО НОВОГО В 1.1 (СКОРОСТЬ)
  • ЯДРО: preempt=full, threadirqs, mitigations=off, nowatchdog. РУТФС:
    squashfs ZSTD. ZRAM-swap (zstd, 50% RAM). SYSCTL: swappiness=10.
    I/O-планировщик none для SSD/flash. Таймеры apt-daily и пр. замаскированы,
    journald volatile 16М, GTK без a11y-моста.
  • QEMU-СОВЕТ: qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m 2048
    icelive.iso (без KVM на хосте используйте -accel tcg,thread=multi).

СОСТАВ АРХИВА
  icelive.iso — гибридный образ: BIOS — GRUB 2.12 (текстовое меню поверх
                фоновой картинки с логотипом K, русский, шрифт unicode.pf2),
                UEFI — свой загрузчик BBTK (splash с логотипом K, F9/Shift —
                recovery), за ним GRUB-EFI с тем же оптимизированным cmdline.
  icelive.img — диск GPT: p1 ESP (FAT32, BBTK + GRUB-EFI + ядро + initrd),
                p2 ROOT (FAT32, rootfs.squashfs), p3 XMDROOT (FAT32: запасное
                ядро, BBTK + GRUB-EFI, xmd.squashfs — recovery).
  screenshots — кадры: GRUB-меню (BIOS), рабочий стол (BIOS/UEFI), окно
                Службы системы XMD, меню jgmenu, kernel panic, а также
                НОВОЕ: меню XMD Recovery и recovery-shell с xmd-fix.

СИСТЕМА — ВСЁ БЕЛОЕ, ОБЫЧНЫЙ ШРИФТ
  Ядро 6.12.117 (~630 пакетов Debian 13). WM — Openbox 3.6 (Clearlooks),
  панель — tint2 ВНИЗУ (белая), рабочий стол — pcmanfm (белые обои, иконки
  ~/Desktop, правый клик — «Создать папку/файл»).
  МЕНЮ — jgmenu: клик по иконке слева на панели (или Alt+M), подразделы
  Системные/Пользовательские/Интернет/Мультимедиа; иконки gnome-icon-theme.
  XMD: xmd-services — X11-приложение (Xlib+Xft): службы systemd со статусом,
  кнопки Запустить/Остановить/Перезапустить/Обновить (Alt+S). CLI xmd:
  status | recovery | panic | help.
  ШРИФТ — DejaVu Sans/Sans Mono (кириллица), Terminus (консоль), unicode.pf2
  (GRUB). Локаль ru_RU.UTF-8, раскладка us/ru (Alt+Shift).
  ЗВУК — PulseAudio (+pavucontrol), ALSA-драйверы ядра, прошивки SOF.
  Сеть — NetworkManager (nmcli / апплет в трее), Wi-Fi-прошивки Intel/Realtek/
  Atheros/Broadcom, curl.

XMD RECOVERY (вход)
  • GRUB: пункты «XMD Recovery: Shell» / «XMD Recovery: Устранение ошибок»
  • UEFI/BBTK: F9 или Shift в splash
  • Из системы: команда «xmd recovery» (ставит \\boot\\xmd.flag и перезагружает)
  • В recovery: меню (стрелки+Enter) или сразу shell; xmd-fix — проверка и
    исправление ФС; \\boot\\xmd.flag сбрасывается пунктом 3 (флаг исчезает,
    следующая загрузка — обычная).

ПАНИКА ЯДРА — только текстовая: GRUB «Демонстрация Kernel Panic» или
команда «xmd panic».

ЗАПИСЬ НА ФЛЕШКУ
  Linux/macOS: dd if=icelive.img of=/dev/sdX bs=4M status=progress
  Windows: Rufus / balenaEtcher (.img, GPT)  |  ISO: dd или Rufus
  QEMU: qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m 2048 icelive.iso

sha256:
"""
items = [("icelive.iso", f"{B}/icelive.iso"), ("icelive.img", f"{B}/icelive.img")]

shots = [
    ("build/shots/white/grub.png",              "screenshots/01-grub-menu-bios.png"),
    ("build/shots/white/desktop.png",           "screenshots/02-desktop-bios.png"),
    ("build/shots/white/xterm-title.png",       "screenshots/03-xterm-title.png"),
    ("build/shots/white/services.png",          "screenshots/04-xmd-services.png"),
    ("build/shots/white/jgmenu.png",            "screenshots/05-jgmenu.png"),
    ("build/shots/white/desktop-uefi.png",      "screenshots/06-desktop-uefi-bbtk.png"),
    ("build/shots/white/panic.png",             "screenshots/07-kernel-panic-text.png"),
    ("build/shots/white/xmd-recovery-menu.png", "screenshots/08-xmd-recovery-menu.png"),
    ("build/shots/white/xmd-recovery-shell.png","screenshots/09-xmd-recovery-shell.png"),
    ("build/shots/white/xmd-recovery-info.png", "screenshots/10-xmd-recovery-info.png"),
]

with zipfile.ZipFile(OUT, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6, allowZip64=True) as zf:
    for name, path in items:
        print(f"упаковка {name} ({os.path.getsize(path)/1e6:.1f} МБ)")
        zf.write(path, arcname=name)
        readme += f"  {sha256(path)}  {name}\n"
    zf.writestr("README.txt", readme)
    for src, arc in shots:
        if os.path.exists(f"/home/z/my-project/{src}"):
            zf.write(f"/home/z/my-project/{src}", arcname=arc)
            print("скриншот:", arc)
        else:
            print("нет кадра:", src)

print(f"готово: {OUT} ({os.path.getsize(OUT)/1e6:.1f} МБ)")
with zipfile.ZipFile(OUT) as zf:
    for i in zf.infolist():
        print(f"  {i.filename:42s} {i.file_size/1e6:9.1f} МБ")
    print("целостность:", "OK" if zf.testzip() is None else "FAIL")
