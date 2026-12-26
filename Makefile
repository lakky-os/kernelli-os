# Kernelli OS — сборка live-ISO (Linux x86_64; на Windows — WSL2 или Docker, см. windows/)
#
# БЫСТРЫЙ СТАРТ (Debian/Ubuntu; на других дистрибутивах то же самое, make deps сам
# определит пакетный менеджер):
#
#   git clone https://github.com/lakky-os/kernelli-os
#   cd kernelli-os
#   make deps      # один раз: gcc/make/python3/PIL/dpkg/curl (+ qemu для make run)
#   make fetch     # скачать deb-кеш Debian trixie (~700 МБ, один раз)
#   make           # собрать build/icelive.iso (GRUB BIOS+UEFI)
#   make run       # запустить ISO в QEMU
#
# Переменные:
#   KERNELLI_BUILD=<dir> — рабочая папка (по умолчанию ./build внутри репозитория)
#
SHELL := /bin/bash
ROOT  := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
export KERNELLI_BUILD ?= $(ROOT)/build
export KERNELLI_UPLOAD ?= $(ROOT)/../upload

S := $(ROOT)/scripts
B := $(KERNELLI_BUILD)

MANIFESTS := full kernel media ru tools qemu_full vlcl10n 160 dev apps essentials

.PHONY: help deps fetch build all iso run run-uefi test test-uefi shot clean distclean release check

help:
	@echo "Kernelli OS — цели make:"
	@echo "  make deps        — установить зависимости хоста (apt/dnf/pacman/zypper/apk)"
	@echo "  make fetch       — скачать deb-кеш Debian trixie в build/debs"
	@echo "  make  (all/iso)  — собрать build/icelive.iso (BIOS+UEFI, без IMG/BBTK)"
	@echo "  make run         — загрузить ISO в QEMU (BIOS)"
	@echo "  make run-uefi    — загрузить ISO в QEMU (UEFI/GRUB)"
	@echo "  make test        — автотест: загрузка + контрольные дампы в serial"
	@echo "  make shot        — скриншот экрана гостя (build/shot.png)"
	@echo "  make clean       — убрать rootfs/squashfs/ISO (deb-кеш остаётся)"
	@echo "  make distclean   — убрать всё, включая deb-кеш и инструменты"
	@echo "  make release     — sha256 + заметки релиза в build/release-notes.md"

deps:
	bash $(S)/install-deps.sh

fetch:
	@mkdir -p $(B)
	@for m in $(MANIFESTS); do \
	  echo "== manifest_$$m =="; \
	  python3 $(S)/fetch_debs.py $(S)/manifest_$$m.txt --include-installed || exit 1; \
	done
	@echo "deb-кеш: $$(ls $(B)/debs/*.deb | wc -l) пакетов в $(B)/debs"

build: all
all: iso
iso:
	bash $(S)/build_161.sh

run:
	bash $(S)/boot_qemu.sh bios iso
	@echo "QEMU запущен. Подключение: python3 $(S)/qmp_act.py dump build/shot.png"

run-uefi:
	bash $(S)/boot_qemu.sh uefi iso

test: iso
	bash $(S)/boot_qemu.sh bios iso
	@sleep 95
	@python3 $(S)/qmp_act.py dump $(B)/shot-test.png
	@grep -E 'OPENBOX-STARTED|BRANDCHECK|WMCHECK' $(B)/boot-test-bios.log | tail -5 || true
	@echo "Скриншот: $(B)/shot-test.png"

test-uefi: iso
	bash $(S)/boot_qemu.sh uefi iso
	@sleep 110
	@python3 $(S)/qmp_act.py dump $(B)/shot-test-uefi.png
	@echo "Скриншот: $(B)/shot-test-uefi.png"

shot:
	python3 $(S)/qmp_act.py dump $(B)/shot.png
	@echo "Скриншот: $(B)/shot.png"

clean:
	rm -rf $(B)/rootfs $(B)/hosttools $(B)/isotree $(B)/iso-cfg \
	       $(B)/iso-root.squashfs $(B)/icelive.iso $(B)/icelive.iso.sha256 \
	       $(B)/initrd.xz $(B)/ovf $(B)/kernel
	@echo "Сборочные артефакты удалены (deb-кеш и tools сохранены: make distclean — убрать всё)"

distclean: clean
	rm -rf $(B)/debs $(B)/tools $(B)/tools2 $(B)/Packages*.gz $(B)/Packages.idx.gz

release: iso
	@sha256sum $(B)/icelive.iso | tee $(B)/icelive.iso.sha256
	@{ echo "Kernelli OS 1.6.1"; echo "==================="; echo; \
	   echo "Файл: icelive.iso (GRUB BIOS+UEFI, без IMG/BBTK)"; echo; \
	   echo "sha256: $$(sha256sum $(B)/icelive.iso | cut -d' ' -f1)"; echo; \
	   echo "Изменения 1.6.1:"; \
	   echo "  - смена WM без перезапуска сессии (панель и стол остаются)"; \
	   echo "  - дубль панели tint2 устранён (единственный экземпляр)"; \
	   echo "  - рамки окон XFWM4 не теряются при запуске приложений"; \
	   echo "  - иконки Adwaita (SVG): чёткие на столе, без пропусков в меню"; \
	   echo "  - выбор разрешения: полный список (gtf/xrandr), автоподгонка"; \
	   echo "  - правый клик по столу: меню ПКManFM (создать папку/файл…)"; \
	   echo "  - ярлыки стола запускаются сразу (trusted + quick_exec)"; \
	   echo "  - BBTK, IMG, XMD-Recovery убраны; XMD Recovery из меню GRUB удалён"; \
	   echo "  - переносимая сборка: make в корне репозитория (Linux/WSL2/Docker)"; } > $(B)/release-notes.md
	@echo "Заметки: $(B)/release-notes.md"

check:
	@bash -n $(S)/build_161.sh && bash -n $(S)/install_xmd_config.sh && bash -n $(S)/build_iso.sh && echo "скрипты OK"
