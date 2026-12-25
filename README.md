# Kernelli OS

Мини live-дистрибутив Linux с графической сессией X11, собственной recovery-системой и быстрым запуском. Внутреннее имя сборки — `icelive`.

Базируется на Debian 13 (trixie), ~800 пакетов, ядро 6.12.117. Система называет себя **Kernelli OS** (`/etc/os-release`, hostname `kernelli`), при этом сохраняется совместимость с пакетной базой Debian (`ID_LIKE=debian`).

![Рабочий стол Kernelli OS](docs/screenshot-desktop.png)

## Возможности

- **Загрузка**: гибридный ISO (BIOS — GRUB 2.12 с русским меню поверх фоновой картинки, UEFI — собственный загрузчик **BBTK** со сплешем и recovery по F9/Shift, далее GRUB-EFI).
- **Диск**: образ GPT из трёх разделов — `p1` ESP (BBTK + GRUB-EFI + ядро + initrd), `p2` ROOT (rootfs.squashfs ~848M), `p3` XMDROOT (запасное ядро, загрузчики, `xmd.squashfs` — recovery).
- **Рабочий стол**: Openbox 3.6 (Clearlooks) + панель tint2 внизу (трей для nm-applet) + меню jgmenu; рабочий стол — pcmanfm (иконки, «Создать папку/файл»).
- **Окна**: перетаскивание за заголовок, кнопки `[_][□][✕]`, двойной клик — максимизация, resize за рамки/углы, Alt+drag, Alt+Tab, Alt+F4.
- **XMD Recovery**: пункты меню «XMD Recovery: Shell» / «Устранение ошибок»; внутри — нормальный bash-shell с цветным промптом, `xmd-fix` реально чинит ФС (fsck -fy ext2/3/4, fsck.vfat) и сбрасывает recovery-флаг `xmd.flag`.
- **XMD-службы**: окно «Службы системы» (Xlib+Xft) со статусом systemd-служб и кнопками Запустить/Остановить/Перезапустить/Обновить (Alt+S); CLI-утилита `xmd` (status | recovery | panic | help).

![Окно служб XMD](docs/screenshot-xmd-services.png)

- **Звук**: PulseAudio 17 (system-mode) + pavucontrol; ALSA-громкость поднимается автоматически, прошивки SOF для современных ноутбуков.
- **Видео/музыка**: VLC 3.0 (H.264/H.265/MP3/FLAC/MKV/AVI...).
- **Интернет**: NetworkManager (Ethernet и Wi-Fi настраиваются сами), апплет в трее, Wi-Fi-прошивки Intel/Realtek/Atheros/Broadcom, DNS с резервами 1.1.1.1/8.8.8.8, curl, Firefox ESR (русский интерфейс), лёгкие surf/NetSurf как альтернатива.
- **Редактор**: Mousepad (GUI), nano (консоль).
- **Диагностика**: пункт меню GRUB «Диагностика: звук, сеть, приложения» и команда `xmd-media-diag` (aplay/pactl/paplay, проверка приложений, nmcli, DNS, HTTP).
- **Скорость**: squashfs с сжатием zstd (быстрая декомпрессия), zram-swap (zstd, 50 % RAM), sysctl-тюнинг, I/O-планировщик `none` для flash/SSD, journald volatile, `preempt=full`/`threadirqs`.
- **Локализация**: ru_RU.UTF-8 (полная), раскладка us/ru (Alt+Shift), шрифты DejaVu/Terminus, консольный шрифт Terminus.

![Меню jgmenu](docs/screenshot-menu.png)

## Меню загрузки

1. Запуск Kernelli OS (X11: Openbox + tint2)
2. Демонстрация Kernel Panic (текстовый режим)
3. XMD Recovery: Shell
4. XMD Recovery: Устранение ошибок
5. Диагностика: звук, сеть, приложения
6. Перезагрузка / Выключение

## Запись на флешку

```bash
# Linux/macOS (образ диска целиком)
dd if=icelive.img of=/dev/sdX bs=4M status=progress
# Windows: Rufus / balenaEtcher (.img, GPT)
```

## Запуск в QEMU

```bash
qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m 2048 icelive.iso
```

## Сборка из исходников

Готовые бинарные образы (ISO/IMG) крупнее 100 МБ, поэтому в git они не входят — публикуются в Releases (или собираются по шагам ниже).

```bash
# 0) инструменты сборки (xorriso, mksquashfs, grub, mtools, kmod...)
python3 scripts/fetch_debs.py scripts/manifest_tools.txt --include-installed
bash scripts/restore_tools.sh

# 1) dev-заголовки X11/Xft для xmd-services
python3 scripts/fetch_debs.py build/devhdr.manifest --extract build/hosttools --include-installed

# 2) полный набор пакетов rootfs (~840 deb'ов, качается в build/debs)
python3 scripts/fetch_debs.py scripts/manifest_full.txt --include-installed
python3 scripts/fetch_debs.py scripts/manifest_media.txt --include-installed
python3 scripts/fetch_debs.py scripts/manifest_kernel.txt --include-installed

# 3) сборка: rootfs -> ядро+depmod -> локаль -> конфиги -> брендинг
#    -> initramfs (если нет build/initrd.xz) -> squashfs(zstd) -> xmd.squashfs -> ISO -> IMG
bash scripts/rebuild_all.sh
```

Требования: Linux x86_64, ~7 ГБ свободного места на диске, доступ к deb.debian.org. Результат: `build/icelive.iso`, `build/icelive.img`.

Ключевые скрипты:

| Скрипт | Назначение |
| --- | --- |
| `scripts/rebuild_all.sh` | полный конвейер сборки (rootfs → ISO → IMG) |
| `scripts/fetch_debs.py` | загрузка deb-пакетов по манифесту с рекурсивным разрешением зависимостей |
| `scripts/configure_rootfs.sh` | пользователи, nsswitch, X, sudo, локаль, темы |
| `scripts/install_xmd_config.sh` | openbox/tint2/jgmenu, XMD-утилиты, медиа-диагностика |
| `scripts/tune_speed.sh` | zram, sysctl, I/O-планировщики — ускорение live-системы |
| `scripts/branding.sh` | брендинг Kernelli OS (os-release, issue, motd, hostname) |
| `scripts/build_xmd.sh` | recovery-образ xmd.squashfs (shell + fsck) |
| `scripts/build_iso.sh` | гибридный ISO (GRUB BIOS + BBTK/GRUB-EFI) |
| `scripts/build_img.sh` | образ диска GPT (ESP/ROOT/XMDROOT) |
| `scripts/bbtk/` | исходники и EFI-файлы загрузчика BBTK |
| `scripts/xmd/xmd-services.c` | окно «Службы системы» (Xlib+Xft) |

## Тесты

`scripts/test_boot.sh`, `scripts/test_xmd.py`, `scripts/boot_qemu.sh` + `scripts/qmp_act.py` — автоматический запуск в QEMU (BIOS/UEFI) с проверкой загрузки по serial-логу и управлением через QMP (скриншоты, клики, drag).

![Перетаскивание окна за заголовок](docs/screenshot-window-drag.png)

---
*Kernelli OS 1.4 · сборка 2025-12 · ядро 6.12.117 · Debian 13 (trixie)*
