# Kernelli OS 1.6.1

Мини Linux live-система с графическим рабочим столом. Базируется на
Debian 13 (trixie), ~840 пакетов, ядро 6.12.117. Полностью русифицирована:
интерфейс, приложения, терминал.

![desktop](docs/screenshot-desktop.png)

## Особенности

- **GRUB для BIOS и UEFI** — единое русское меню, gfxmode=auto (автоподгонка
  под экран), memtest86+, консольный режим, диагностика. Собственные
  загрузчики BBTK и образы IMG **убраны** (1.6.1: только ISO).
- **X11-сессия**: Openbox **или XFWM4** — переключение **на живую**, без
  перезапуска сессии (панель, обои и открытые окна остаются). Панель tint2
  (цельная чёрная, белые часы), меню jgmenu, рабочий стол pcmanfm — всё
  на русском.
- **Настройки Kernelli OS** (`kernelli-settings`, GTK 3, C): боковая панель
  с иконками Adwaita в стиле gnome-control-center. Разделы: **Обои** (галерея
  из 7 фонов + белый фон), **Звук** (громкость, mute, pavucontrol), **Экран**
  (полный список разрешений — недостающие режимы добавляются через gtf/xrandr;
  автоподгонка), **Оконный менеджер** (выбор WM, установка своего WM из .deb
  или репозитория), **О системе**.
- **Правый клик по рабочему столу** — меню pcmanfm: создать папку/файл,
  обои, терминал.
- **Ярлыки стола запускаются сразу** — trusted + quick_exec, без диалога
  «Запустить файл…».
- **Одна панель tint2** — защита от дублей при перезапуске сессии.
- **Чёткие иконки Adwaita** (SVG + кеш загрузчиков gdk-pixbuf): на рабочем
  столе и во всех меню.
- **Полный apt в live-сессии**: корень — overlay (tmpfs поверх squashfs),
  sources.list Debian trixie. `apt-get update && apt-get install ...` работает
  сразу.
- **Установка на диск**: Calamares 3.3 + конфигурация Kernelli (unpackfs берёт
  /run/live/medium/live/rootfs.squashfs — носитель монтируется initramfs).
  Ярлык «Установить Kernelli OS» на рабочем столе.
- **Приложения**: Firefox ESR (рус.), VLC, **nomacs** (просмотр всех
  графических форматов, назначен по умолчанию), **kolourpaint** (Paint),
  **xfce4-terminal** (терминал Xubuntu), xterm, Mousepad, nano,
  NetworkManager + nm-applet.
- **Аудио**: PulseAudio в системном режиме, alsactl init + размутирование,
  авто-догрузка module-detect. Микшер pavucontrol.
- **Брендинг**: система называет себя Kernelli OS (os-release, lsb-release,
  motd, hostname), а не Debian.

## Сборка (Linux / Windows / Docker)

Сборка **не привязана к путям** — всё относительное от корня репозитория.

### Linux

```bash
git clone https://github.com/lakky-os/kernelli-os
cd kernelli-os
make deps      # зависимости хоста: gcc, make, python3+PIL, dpkg, curl (apt/dnf/pacman/zypper/apk — авто)
make fetch     # deb-кеш Debian trixie (~700 МБ) в build/debs
make           # сборка build/icelive.iso (идемпотентно: rootfs/ядро/initramfs кешируются)
make run       # загрузить ISO в QEMU
make test      # автотест загрузки + скриншот build/shot-test.png
```

### Windows

* **WSL2**: запустите `windows\build-kernelli.bat` — он поставит WSL2+Ubuntu,
  зависимости и запустит `make` внутри WSL. Готовый ISO: `build\icelive.iso`.
* **Docker**: `docker build -t kernelli-build .` и
  `docker run --rm -v "%cd%\out:/kernelli/out" kernelli-build` — ISO в `out\`.

### Ключевые скрипты

| Файл | Назначение |
| --- | --- |
| `Makefile` | точка входа: `make deps / fetch / run / test / release` |
| `scripts/build_161.sh` | полный конвейер сборки 1.6.1 (rootfs → squashfs → ISO) |
| `scripts/fetch_debs.py` | загрузка deb-кеша по манифесту с зависимостями |
| `scripts/install_xmd_config.sh` | конфигурация системы: сессия, панель, меню, apt, обои |
| `scripts/settings_app161.c` | исходник kernelli-settings (GTK3) |
| `scripts/calamares_config.sh` | конфигурация установщика Calamares |
| `scripts/build_iso.sh` | гибридный ISO: GRUB BIOS (El Torito) + GRUB UEFI (efi.img) |
| `scripts/boot_qemu.sh`, `scripts/qmp_act.py` | автотесты в QEMU (скриншоты, клики, ввод) |

## История версий

- **1.6.1** — смена WM «на живую» (сессия в цикле, панель/стол не
  перезапускаются); дубль панели tint2 устранён; рамки XFWM4 больше не
  теряются; иконки Adwaita SVG — чёткие и без пропусков; выбор разрешения:
  полный список режимов (gtf/xrandr --newmode/--addmode) + автоподгонка;
  правый клик по столу — меню pcmanfm; ярлыки стола запускаются сразу
  (trusted + quick_exec); **BBTK, IMG и XMD-Recovery убраны полностью**
  (ISO без xmd.squashfs, GRUB без recovery-пунктов); переносимая сборка
  `make` для Linux/WSL2/Docker.
- **1.6.0** — BBTK убран (GRUB для BIOS и UEFI, gfxmode=auto); чёрная
  полупрозрачная панель tint2 с белыми часами; иконки Adwaita и новая иконка
  настроек; kernelli-settings 2.0 (Обои/Звук/Экран/Оконный менеджер/
  О системе); выбор и установка своего WM (XFWM4 предустановлен) +
  xfce4-terminal; nomacs (все форматы, по умолчанию); kolourpaint (Paint);
  memtest86+ в меню GRUB; полный apt в live-сессии; Calamares + ярлык
  установки; автоподгонка разрешения экрана.
- **1.5.0** — приложение «Настройки Kernelli OS» на GTK 3, галерея из 7
  обоев, ALSA→PulseAudio (`asound.conf` type pulse), брендинг 1.5.0.
- **1.4.2** — исправление звука: pulse в группе audio, старт PA после
  sound.target, fallback module-detect, tsched=0.
- **1.4.1** — полная русификация: localedef ru_RU.UTF-8, Firefox l10n-ru,
  vlc-l10n, manpages-ru, русские меню/сообщения.
- **1.4** — звук (PulseAudio+pavucontrol), VLC, NetworkManager+nm-applet,
  Firefox ESR, Mousepad, диагностика из GRUB.

## Релизы

Готовые ISO — на странице **Releases** GitHub-репозитория
(<https://github.com/lakky-os/kernelli-os/releases>): в каждом релизе
исходный код (автоматически) и `icelive.iso` с контрольной суммой.

QEMU со звуком: `bash run-kernelli-qemu.sh icelive.iso` (QEMU по умолчанию
не подключает звуковую карту — отсюда «только писк» в VLC/Firefox).

![terminal](docs/screenshot-terminal-ru.png)
