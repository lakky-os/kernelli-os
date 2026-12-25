#!/usr/bin/env python3
"""Сборка icelive-src.zip: исходники KernelOS + Makefile + README для сборки на ПК."""
import zipfile, os

S = "/home/z/my-project/scripts"
DL = "/home/z/my-project/download"
OUT = f"{DL}/icelive-src.zip"
os.makedirs(DL, exist_ok=True)

FILES = [
    # сборочный конвейер
    ("Makefile",                   "Makefile"),
    ("rebuild_all.sh",             "scripts/rebuild_all.sh"),
    ("restore_tools.sh",           "scripts/restore_tools.sh"),
    ("restore_qemu.py",            "scripts/restore_qemu.py"),
    ("restore_xmd_cli.sh",         "scripts/restore_xmd_cli.sh"),
    ("fetch_extra.py",             "scripts/fetch_extra.py"),
    ("fetch_pkgs.py",              "scripts/fetch_pkgs.py"),
    ("pkgbuild.py",                "scripts/pkgbuild.py"),
    ("dev_extract.py",             "scripts/dev_extract.py"),
    ("rebuild_rootfs.sh",          "scripts/rebuild_rootfs.sh"),
    ("fix_symlinks.py",            "scripts/fix_symlinks.py"),
    ("configure_rootfs.sh",        "scripts/configure_rootfs.sh"),
    ("configure_xmd.sh",           "scripts/configure_xmd.sh"),
    ("extras_rootfs.sh",           "scripts/extras_rootfs.sh"),
    ("install_xmd_config.sh",      "scripts/install_xmd_config.sh"),
    ("make_fonts.py",              "scripts/make_fonts.py"),
    ("make_wallpaper.py",          "scripts/make_wallpaper.py"),
    ("make_icons.py",              "scripts/make_icons.py"),
    ("make_grub_theme.py",         "scripts/make_grub_theme.py"),
    ("make_logo.py",               "scripts/make_logo.py"),
    ("make_font.py",               "scripts/make_font.py"),
    ("make_pixbufcache.sh",        "scripts/make_pixbufcache.sh"),
    ("i18n_redirect.c",            "scripts/i18n_redirect.c"),
    ("build_initramfs.sh",         "scripts/build_initramfs.sh"),
    ("mkinitramfs.py",             "scripts/mkinitramfs.py"),
    ("build_iso.sh",               "scripts/build_iso.sh"),
    ("build_img.sh",               "scripts/build_img.sh"),
    ("pack_images.sh",             "scripts/pack_images.sh"),
    ("pack_zip.py",                "scripts/pack_zip.py"),
    ("pack_sources.py",            "scripts/pack_sources.py"),
    ("test_boot.sh",               "scripts/test_boot.sh"),
    ("shot2.py",                   "scripts/shot2.py"),
    ("qmp_shot.py",                "scripts/qmp_shot.py"),
    ("dbg_click.py",               "scripts/dbg_click.py"),
    ("upload_gofile.py",           "scripts/upload_gofile.py"),
    ("write_makefile.py",          "scripts/write_makefile.py"),
    ("patch_openbox_theme.py",     "scripts/patch_openbox_theme.py"),
    # XMD: приложения и библиотеки
    ("xmd/xmd.h",                  "scripts/xmd/xmd.h"),
    ("xmd/libxmd.c",               "scripts/xmd/libxmd.c"),
    ("xmd/xmd-run.c",              "scripts/xmd/xmd-run.c"),
    ("xmd/xmd-fbsplash.c",         "scripts/xmd/xmd-fbsplash.c"),
    ("xmd/xmd-fbpanic.c",          "scripts/xmd/xmd-fbpanic.c"),
    ("xmd/xmd-wall.c",             "scripts/xmd/xmd-wall.c"),
    ("xmd/xmd-services.c",         "scripts/xmd/xmd-services.c"),
    ("xmd/xmd_fb.h",               "scripts/xmd/xmd_fb.h"),
    ("xmd/xmd_font.h",             "scripts/xmd/xmd_font.h"),
    ("xmd/xmd-panel.c",            "scripts/xmd/xmd-panel.c"),
    ("xmd/xmd_panel_blocks.h",     "scripts/xmd/xmd_panel_blocks.h"),
    ("xmd/xmd-menu.c",             "scripts/xmd/xmd-menu.c"),
    ("xmd/xmd_fbpanic.c.bak",      None),
    # BBTK (свой UEFI-загрузчик)
    ("bbtk/bbtk.c",                "scripts/bbtk/bbtk.c"),
    ("bbtk/bbtk_font.h",           "scripts/bbtk/bbtk_font.h"),
    ("bbtk/bbtk_logo.h",           "scripts/bbtk/bbtk_logo.h"),
    ("bbtk/build_bbtk.sh",         "scripts/bbtk/build_bbtk.sh"),
    ("bbtk/build_grub_chain.sh",   "scripts/bbtk/build_grub_chain.sh"),
    ("bbtk/k_logo.png",            "scripts/bbtk/k_logo.png"),
    ("bbtk/k_logo_256.png",        "scripts/bbtk/k_logo_256.png"),
]

readme = """KernelOS 1.0 — ИСХОДНИКИ (сборка на своём Linux-ПК)
====================================================

ЧТО ЭТО
  Мини-ОС на ядре Debian 6.12.117: X11 + Openbox + tint2 + jgmenu,
  свой UEFI-загрузчик BBTK (splash K, F9/Shift — recovery), раздел
  восстановления XMD, сплеш на framebuffer, свой kernel panic
  (красный фон #E62E25, серое окно, кнопка XMD Recovery),
  шрифт XYZKonpyuta ALT везде (GRUB pf2, консоль PSF2, X11, fb),
  русский язык (локаль ru_RU.UTF-8, раскладка us/ru по Alt+Shift),
  реальные иконки GNOME (gnome-icon-theme), формат приложений .xapp.

СОСТАВ
  Makefile              — все цели: make all / tools / rootfs / kernel /
                          fonts / assets / xmd / config / initramfs /
                          squash / grub-theme / iso / img / zip / src / upload
  scripts/rebuild_all.sh — то же одной командой (bash scripts/rebuild_all.sh)
  scripts/xmd/*.c,*.h   — приложения: libxmd (реестр .xapp), xmd-run,
                          xmd-fbsplash/xmd-fbpanic (framebuffer),
                          xmd-wall (рабочий стол: обои + иконки ~/Desktop),
                          xmd-services (просмотр служб, чистый X11),
                          xmd_panel/xmd_menu (recovery)
  scripts/bbtk/bbtk.c   — свой UEFI-загрузчик BBTK (Bridge To Bootloader
                          To Kernel) + шрифт/логотип
  scripts/make_*.py     — генераторы: шрифты PSF2/pf2/xmd_font.h из
                          XYZKonpyutaALT-Regular.otf, обои, иконки GNU,
                          тема GRUB (Ventoy-стиль)
  scripts/build_*.sh    — initramfs, ISO (xorriso), IMG (GPT: ESP+ROOT+XMDROOT)
  scripts/install_xmd_config.sh — вся конфигурация системы
  scripts/shot2.py      — QEMU-скриншоты (QMP)

ЧТО НУЖНО НА ПК
  1. Linux x86_64: gcc, make, python3 (PIL/Pillow), dpkg-deb, cpio, xz.
  2. deb-кеш: build/debs/*.deb (558 пакетов Debian 13) + индекс build/Packages
     — можно собрать заново scripts/fetch_pkgs.py (нужен интернет).
  3. upload/XYZKonpyutaALTFixed-Regular.otf, kernelios_wallpaper.png,
     icon_tint2.png (пользовательские ассеты).
  4. gtk4dev (dev-пакеты GTK4) собираются: python3 scripts/dev_extract.py
     build/tools/gtk4dev libgtk-4-dev
  5. QEMU+OVMF для тестов: python3 scripts/restore_qemu.py

СБОРКА
  cp -r исходники в ~/kernelos, положить build/debs и upload/*, затем:
    make all          # tools -> rootfs -> kernel -> fonts -> assets -> xmd
                      # -> config -> initramfs -> squash -> grub-theme
                      # -> iso -> img -> zip
  Результат: build/icelive.iso, build/icelive.img, download/icelive.zip.

СТРУКТУРА СИСТЕМЫ
  GRUB (BIOS)  -> vmlinuz + initrd.xz (busybox, сплеш) -> overlay -> systemd
  BBTK (UEFI)  -> то же самое; F9/Shift -> XMD ROOT (recovery)
  Сессия: xmd-x.service -> xinit -> Openbox + tint2 (панель снизу) +
          xmd-wall (рабочий стол) ; jgmenu по клику на иконку панели.
  Своё приложение: файл *.xapp в /usr/share/xmd/apps, запуск xmd-run <имя>.

sha256 исходников — в icelive-src.zip рядом с README (файл SOURCES.sha256).
"""

include = []
for src, arc in FILES:
    if arc is None:
        continue
    path = os.path.join(S, src)
    if os.path.exists(path):
        include.append((path, arc))
    else:
        print("нет файла (пропуск):", src)

import hashlib
h_all = hashlib.sha256()
with zipfile.ZipFile(OUT, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9, allowZip64=True) as zf:
    zf.writestr("README.txt", readme)
    for path, arc in include:
        zf.write(path, arcname=arc)
        data = open(path, "rb").read()
        h_all.update(data)
    zf.writestr("SOURCES.sha256", h_all.hexdigest() + "  (все исходники одним пакетом)\n")

print(f"готово: {OUT} ({os.path.getsize(OUT)/1e6:.2f} МБ), файлов: {len(include)+2}")
with zipfile.ZipFile(OUT) as zf:
    print("целостность:", "OK" if zf.testzip() is None else "FAIL")
    for i in zf.infolist()[:8]:
        print(f"  {i.filename}")
    print("  ...")
