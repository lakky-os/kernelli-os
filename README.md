# Kernelli OS 1.6.5

Компактный live-дистрибутив Linux на базе Debian 13 (trixie), ядро 6.12.
Русский интерфейс, X11 (Openbox + tint2 + jgmenu), обновления через GitHub.
Репозиторий проекта: `lakky-os/kernelli-os`, канал обновлений: `lakky-os/kerneliols-updates`.

## Что нового в 1.6.5

**Восстановление всего, что пропало в 1.6.2–1.6.3** (компоненты — из рабочей 1.6.1):

1. **Обновления работают**: возвращена утилита zstd (без неё `tar --zstd`
   не распаковывал пакет — любое обновление падало); исправлен kos-updater
   (пустой «Код ошибки» — переменная не выходила из субшелла).
2. **Блокнот** (mousepad) — вернулся вместе с пунктом меню.
3. **Настройки** — приложение kernelli-settings + раздел меню Настройки.
4. **Иконки в меню** — `icon_theme = gnome` (категории + приложения + стрелки).
5. **Все старые обои** — 7 штук из 1.6.0/1.6.1 + переключатель
   kos-set-wallpaper (Настройки → Обои); по умолчанию — «Волны».
6. Права `/home/user` (775, как в 1.6.1) и конфиг pcmanfm — обои
   показываются снова.

## Что нового в 1.6.4

**Тестовое обновление для проверки механизма обновлений целиком.**

1. **Файл версии входит в пакет обновления** (`etc/kernelli/version`,
   `etc/os-release`) — исправление: в пакете 1.6.3 его не было, и после
   обновления система продолжала показывать 1.6.2, а kos-updater предлагал
   установить 1.6.3 заново. Теперь версия отслеживается корректно.
2. **kos-hello обновлён**: показывает версию системы, дату последнего
   обновления (маркер `/usr/share/kernelli/last-update`) и число записей
   в журнале обновлений.
3. `make_update.py` работает и без zstd CLI (fallback на модуль zstandard).

## Что нового в 1.6.3

1. **Тестовое обновление** — новая система обновлений проверена на практике:
   приложение «Тест обновлений KernelOS» (kos-hello) добавляется прямо через
   kos-updater и появляется в меню.
2. **Возвращена кнопка ОС с иконкой** на панель tint2 (клик — открытие меню).
3. **Меню полностью русское**: Интернет, Мультимедиа, Стандартные, Графика,
   Настройки, Система (статичный `menu.csv` + desktop-directories).
4. **GRUB**: обои с kernelios_icon, русский текст меню (unicode.pf2), фирменная тема
   (см. `grub-163-final.png`).
5. **Установщик исправлен**: ошибка «нет разделов» устранена (DBus-активация
   KPMCore), разделы диска видны в Calamares.
6. **Интернет**: пользователь добавлен в группы netdev/sudo и др., NetworkManager
   настроен (`config/etc/NetworkManager`, `config/etc/network`).
7. **VLC 3.0.24** предустановлен (иконка в панели).

## Что нового в 1.6.2

1. **Надёжность обновителя**: две попытки загрузки манифеста (curl → wget,
   пауза 2 с) при нестабильной сети/Wi-Fi.
2. **min_version в манифесте**: сервер может задать минимальную версию ОС для
   автообновления; слишком старые системы получают внятное сообщение
   (скачать новый ISO) вместо молчаливого отказа.
3. **Тестируемость**: пути обновителя переопределяются переменными
   окружения (KOS_UPDATER_CONF, KOS_VERSION_FILE, …) — обновитель покрыт
   автотестом `scripts/test-kos-updater.sh`.
4. Сервер обновлений перенесён в репозиторий `lakky-os/kerneliols-updates`.

## Что нового в 1.6.0

1. **«Обновление KernelOS» в Настройках** — обновление системы без скачивания
   ISO-образа. Обновления приходят из GitHub-репозитория (пока у проекта нет
   своего сайта). См. `scripts/README-updates-RU.md`.
2. **Исправлена установка** — в 1.5.0 Calamares не запускался с ошибкой
   «Ошибка инициализации Calamares … не удалось загрузить модули: welcome@welcome».
   В 1.6.0:
   - добавлены все зависимости QML (qml6-module-qtquick-*),
   - создан каталог /etc/calamares/qml (Calamares 3.3 без него не стартует),
   - собственный брендинг `kernelli` (branding.desc + слайд-шоу),
   - полный набор конфигураций модулей (welcome, partition, users, …),
   - установка протестирована: все модули загружаются, приветственная страница
     работает (см. `installer-welcome-test.png`).
3. **Улучшения установщика**: офлайн-совместимый bootloader-config,
   очистка live-остатков в установленной системе (kos-installer-cleanup),
   удаление live-пользователя (removeuser), UEFI+BIOS загрузчики.
4. Обновление базовых пакетов Debian 13.8, ядро 6.12.122.

## Структура проекта

```
kernelli-os/
├── assets/                        — обои, логотипы, иконки (генерируются scripts/gen_assets.py)
├── config/
│   ├── usr/bin/kos-updater        — скрипт обновления ОС (zenity + python3)
│   ├── usr/bin/install-kernelli   — запуск установщика (sudo/pkexec)
│   ├── etc/                       — конфигурация ОС (os-release, locale, keyboard, …)
│   ├── etc/calamares/…            — КОНФИГУРАЦИЯ УСТАНОВЩИКА (см. ниже)
│   └── usr/lib/calamares/modules/ — фирменный модуль kos-installer-cleanup
├── scripts/
│   ├── make_update.py             — сборка пакета обновления + manifest.json
│   ├── README-updates-RU.md       — как выпускать обновления через GitHub
│   ├── test-kos-updater.sh        — автотест обновителя
│   └── gen_assets.py              — генератор ассетов
├── dist/
│   ├── payload-1.6.2/             — payload пакета обновления 1.6.2
│   ├── payload-1.6.3/             — payload пакета обновления 1.6.3 (kos-hello + меню + панель)
│   ├── payload-1.6.4/             — payload пакета обновления 1.6.4 (тест механизма + файл версии)
│   └── manifest.json, kerneliols-update-1.6.4.tar.zst
├── desktop-boot-test.png          — скриншот загрузки (QEMU)
├── desktop-163-v3.png            — рабочий стол 1.6.3 (меню, панель)
├── grub-163-final.png            — тема GRUB 1.6.3 (обои + русский текст)
└── installer-welcome-test.png    — скриншот установщика
```

## Конфигурация Calamares (исправление welcome@welcome)

```
config/calamares/
├── settings.conf                  — последовательность модулей (show/exec/show)
├── branding/kernelli/             — branding.desc, logo.png, slide.png, slideshow.qml
│                                    (slideshowAPI: 2 — обязателен для Calamares 3.3)
├── qml/calamares/slideshow/       — БАЗОВЫЕ QML Calamares; БЕЗ каталога /etc/calamares/qml
│                                    установщик падает «Cowardly refusing to continue
│                                    startup without a QML directory»
└── modules/*.conf                 — welcome/locale/keyboard/partition/users/displaymanager/
                                     fstab/machineid/mount/packages/finished/unpackfs/
                                     bootloader/luksopenswaphookcfg/removeuser
```

Сборка (rootless, через proot): скрипты в `/home/z/my-project/kos-build/` —
`get-tools.sh`, `phase-a/b/c.sh`, `integrate.sh`, `finalize.sh`, `build-iso2.sh`.

## Состав системы

- База: Debian 13 (trixie), ~750 пакетов, ядро 6.12.122+deb13-amd64
- Рабочий стол: X11, Openbox, tint2, jgmenu, pcmanfm, lxterminal, mousepad
- Интернет: Firefox ESR (ru), NetworkManager + nm-applet
- Звук: PipeWire + WirePlumber + pavucontrol
- Установщик: Calamares 3.3.14 + kpmcore, grub-efi/shim, ext4/btrfs/xfs/f2fs, LUKS
- Обновление: kos-updater (GitHub), zenity, polkit
- Live: live-boot/live-config, автологин user (пароль live, sudo без пароля)
- Локаль: ru_RU.UTF-8, раскладка us+ru (Alt+Shift)

## Сборка ISO

ISO: `kerneliols-1.6.5.iso` (~0.9 ГБ, BIOS + UEFI, метка KERNELLI165).
Загрузка проверена в QEMU: ядро → initramfs (live-boot) → systemd →
lightdm → автологин → рабочий стол Openbox/tint2 (`desktop-boot-test.png`).
