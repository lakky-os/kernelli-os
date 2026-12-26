# Kernelli OS 1.6.0

Мини Linux live-система с графическим рабочим столом и системой восстановления.
Базируется на Debian 13 (trixie), ~840 пакетов, ядро 6.12.117. Полностью
русифицирована: интерфейс, приложения, терминал.

![desktop](docs/screenshot-desktop.png)

## Особенности

- **GRUB для BIOS и UEFI** (собственный загрузчик BBTK убран в 1.6): единое
  русское меню, gfxmode=auto (автоподгонка под экран), пункты memtest86+
  и консольного режима.
- **X11-сессия**: Openbox **или XFWM4** (переключается в настройках), панель
  tint2 (цельная полупрозрачная чёрная, белые часы), меню jgmenu, рабочий стол
  pcmanfm — всё на русском.
- **XMD Recovery** — отдельный recovery-раздел (xmd.squashfs): root-shell
  с исправлением ошибок ФС (e2fsck/fsck.vfat), журналами и восстановлением
  загрузки; попадание — пункт «XMD Recovery» в меню GRUB.
- **Настройки Kernelli OS** (`kernelli-settings`, GTK 3, C): боковая панель
  с иконками Adwaita в стиле gnome-control-center. Разделы: **Обои** (галерея
  из 7 фонов + белый фон, клик применяет и сохраняет), **Звук** (громкость,
  mute, pavucontrol), **Экран** (разрешения xrandr), **Оконный менеджер**
  (выбор WM: Openbox/XFWM4 и другие установленные; установка своего WM из
  .deb или из репозитория; перезапуск сессии), **О системе**. Иконка
  приложения и ярлыки на рабочем столе — из темы Adwaita.
- **Полный apt в live-сессии**: корень — overlay (tmpfs поверх squashfs),
  sources.list Debian trixie (main/contrib/non-free/non-free-firmware),
  DNS через NM. `apt-get update && apt-get install ...` работает сразу.
- **Установка на диск**: Calamares 3.3 + конфигурация Kernelli (unpackfs берёт
  /run/live/medium/live/rootfs.squashfs — носитель монтируется initramfs).
  Ярлык «Установить Kernelli OS» на рабочем столе.
- **Приложения**: Firefox ESR (рус.), VLC, **nomacs** (просмотр всех
  графических форматов, назначен по умолчанию), **kolourpaint** (Paint),
  **xfce4-terminal** (терминал Xubuntu), Mousepad, nano, NetworkManager
  + nm-applet.
- **Иконки Adwaita** (gtk-3/gtk-4/jgmenu), курсор Adwaita, шрифт DejaVu.
- **Аудио**: PulseAudio в системном режиме, alsactl init + размутирование,
  авто-догрузка module-detect. Микшер pavucontrol.
- **Брендинг**: система называет себя Kernelli OS (os-release, lsb-release,
  motd, hostname), а не Debian.

## Сборка

```bash
# 1) deb-кеш Debian 13 (main + non-free-firmware + non-free)
for m in full kernel media ru tools qemu_full vlcl10n 160; do
  python3 scripts/fetch_debs.py scripts/manifest_$m.txt --include-installed
done

# 2) полная пересборка 1.6: hosttools -> rootfs -> ядро -> initramfs ->
#    конфиги -> squashfs -> xmd -> IMG -> ISO (с экономией места на диске)
bash scripts/build_160.sh

# 3) загрузочный тест в QEMU (BIOS/UEFI, serial-лог: build/boot-test-*.log)
bash scripts/boot_qemu.sh bios iso
bash scripts/boot_qemu.sh uefi iso
```

Ключевые скрипты:

| Файл | Назначение |
| --- | --- |
| `scripts/build_160.sh` | полный конвейер сборки 1.6 (rootfs → IMG + ISO) |
| `scripts/fetch_debs.py` | загрузка deb-кеша по манифесту с разрешением зависимостей |
| `scripts/install_xmd_config.sh` | конфигурация системы: X-сессия, панель, меню, apt, обои |
| `scripts/settings_app160.c` | исходник kernelli-settings (GTK3) |
| `scripts/calamares_config.sh` | конфигурация установщика Calamares |
| `scripts/build_iso.sh` | гибридный ISO: GRUB BIOS (El Torito) + GRUB UEFI (efi.img) |
| `scripts/build_img.sh` | GPT-образ диска для флешки (ESP + ROOT + XMDROOT) |
| `scripts/build_xmd.sh` | recovery-образ xmd.squashfs |
| `scripts/boot_qemu.sh`, `scripts/qmp_act.py` | автотесты в QEMU (скриншоты, клики, ввод) |

## История версий

- **1.6.0** — BBTK убран (GRUB для BIOS и UEFI, gfxmode=auto); чёрная
  полупрозрачная панель tint2 с белыми часами; иконки Adwaita и новая иконка
  настроек (в приложении и на рабочем столе); kernelli-settings 2.0 (боковая
  панель в стиле gnome-control-center: Обои/Звук/Экран/Оконный менеджер/
  О системе); выбор и установка своего WM (XFWM4 предустановлен) +
  xfce4-terminal; nomacs (просмотр всех форматов, по умолчанию); kolourpaint
  (Paint); memtest86+ в меню GRUB; полный apt в live-сессии; Calamares
  + ярлык «Установить Kernelli OS»; автоподгонка разрешения экрана
  (xrandr --auto, gfxmode=auto).
- **1.5.0** — приложение «Настройки Kernelli OS» на GTK 3, галерея из 7
  обоев, ALSA→PulseAudio (`asound.conf` type pulse), брендинг 1.5.0.
  Полное описание — `docs/Kernelli-OS-1.5-README.txt`.
- **1.4.2** — исправление звука: pulse в группе audio, старт PA после
  sound.target, fallback module-detect, tsched=0.
- **1.4.1** — полная русификация: localedef ru_RU.UTF-8, Firefox l10n-ru,
  vlc-l10n, manpages-ru, русские меню/сообщения.
- **1.4** — звук (PulseAudio+pavucontrol), VLC, NetworkManager+nm-applet,
  Firefox ESR, Mousepad, диагностика из GRUB.
- **1.0** — база: XMD recovery, Openbox+Tint2+jgmenu, брендинг Kernelli OS.

## Выпущенные образы

- `icelive.iso` — гибридный ISO (GRUB BIOS + GRUB UEFI), ~1.4 ГБ
- `icelive.img` — GPT-диск для записи на флешку целиком (UEFI), ~1.6 ГБ

sha256 (сборка 2026-12-26, 1.6.0, ISO от 09:10 / IMG от 09:53):

```
10b0ec80b3755165fac1e74baf0ee55b6f775ecad0da1b545edfa3c00eae1aa8  icelive.iso
ce263f64703afb4ba1a42524ffc10f6152136155b739acda2060e0ce89d948c1  icelive.img
```

QEMU со звуком: `bash run-kernelli-qemu.sh icelive.iso` (QEMU по умолчанию
не подключает звуковую карту — отсюда «только писк» в VLC/Firefox).

![terminal](docs/screenshot-terminal-ru.png)
