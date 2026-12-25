# Kernelli OS 1.4.2

Мини Linux live-система с графическим рабочим столом, своим UEFI-загрузчиком
и системой восстановления. Базируется на Debian 13 (trixie), ~840 пакетов,
ядро 6.12.117. Полностью русифицирована: интерфейс, приложения, терминал.

![desktop](docs/screenshot-desktop.png)

## Особенности

- **Свой UEFI-загрузчик BBTK** (C, без GRUB на основном пути): сплэш с логотипом
  K, меню F9/Shift → XMD Recovery. BIOS — GRUB 2.12 с русским меню.
- **X11-сессия**: Openbox (перетаскивание окон, Alt+F4), панель tint2, меню
  jgmenu, рабочий стол pcmanfm — всё на русском.
- **XMD Recovery** — отдельный recovery-раздел (xmd.squashfs): root-shell
  с исправлением ошибок ФС (e2fsck/fsck.vfat), журналами и восстановлением
  загрузки; попадание — F9/Shift в сплэше BBTK или пункт GRUB.
- **Аудио**: PulseAudio в системном режиме (сокет /var/run/pulse/native),
  alsactl init + размутирование, авто-догрузка module-detect для «поздних»
  карт (SOF/USB). Микшер pavucontrol. Прошивки SOF/iwlwifi/Realtek/Atheros/Broadcom.
- **Медиа/сеть**: VLC 3.0, Firefox ESR (рус.), Mousepad, nano, NetworkManager
  + nm-applet (Ethernet/Wi-Fi), resolv через NM с резервными DNS.
- **Диагностика**: пункт GRUB «Диагностика: звук, сеть, приложения»
  (xmd-media-diag: aplay/pactl/paplay, nmcli, DNS, HTTP) и демо Kernel Panic.
- **Брендинг**: система называет себя Kernelli OS (/etc/os-release, lsb-release,
  motd, hostname), а не Debian.

## Сборка

```bash
# 1) deb-кеш Debian 13 (main + non-free-firmware + non-free)
python3 scripts/fetch_debs.py scripts/manifest_full.txt --include-installed

# 2) инструменты сборки (mksquashfs/xorriso/mtools/grub-mkimage/qemu) в build/tools
bash scripts/restore_tools.sh

# 3) полная пересборка: rootfs -> ядро -> локаль -> конфиги -> squashfs -> ISO -> IMG
bash scripts/rebuild_all.sh

# 4) загрузочный тест в QEMU (BIOS/UEFI, serial-лог: build/boot-test-*.log)
bash scripts/boot_qemu.sh bios iso
bash scripts/boot_qemu.sh uefi iso
```

Ключевые скрипты:

| Файл | Назначение |
| --- | --- |
| `scripts/rebuild_all.sh` | полный конвейер сборки (rootfs → ISO + IMG) |
| `scripts/fetch_debs.py` | загрузка deb-кеша по манифесту с разрешением зависимостей |
| `scripts/incremental_fill.py` | дозапаковка догруженных пакетов в готовую rootfs + dpkg status |
| `scripts/install_xmd_config.sh` | конфигурация системы: X-сессия, аудио (xmd-audio.service), меню, локаль |
| `scripts/build_iso.sh` | гибридный ISO (BIOS GRUB + UEFI BBTK) |
| `scripts/build_img.sh` | GPT-образ диска для флешки (ESP + ROOT + XMDROOT) |
| `scripts/build_xmd.sh` | recovery-образ xmd.squashfs |
| `scripts/boot_qemu.sh`, `scripts/qmp_act.py` | автотесты в QEMU (скриншоты, клики, ввод) |

Аудио-конвейер: `xmd-audio.service` стартует PulseAudio строго после
`sound.target` (иначе udev-monitor PA не увидит карту — см. историю 1.4.2),
`alsactl init 0` размучивает миксеры; если реального sink'а нет через 6/16 с —
догружается `module-detect`. Проверка: `xmd-media-diag` в гостевой системе.

## История версий

- **1.4.2** — исправление звука: pulse в группе audio, старт PA после
  sound.target, fallback module-detect, tsched=0; восстановлен deb-кеш.
- **1.4.1** — полная русификация: localedef ru_RU.UTF-8, Firefox l10n-ru,
  vlc-l10n, manpages-ru, русские меню/сообщения.
- **1.4** — звук (PulseAudio+pavucontrol), VLC, NetworkManager+nm-applet,
  Firefox ESR, Mousepad, диагностика из GRUB.
- **1.0** — база: BBTK, XMD recovery, Openbox+Tint2+jgmenu, брендинг Kernelli OS.

## Выпущенные образы

- `icelive.iso` — гибридный ISO (BIOS GRUB / UEFI BBTK), ~1.2 ГБ
- `icelive.img` — GPT-диск для записи на флешку целиком, ~1.4 ГБ

sha256 (сборка 2026-12-25):

```
1954ae8a23f1dc32e286b68fb22ba55a0b74392d514ac3f53a2a9940e0e43b26  icelive.iso
c042ee752b7615d439f3e4dfc09a4e100143d08294a104342b34c079f2f33366  icelive.img
```

![terminal](docs/screenshot-terminal-ru.png)
