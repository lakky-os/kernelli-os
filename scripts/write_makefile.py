#!/usr/bin/env python3
"""Перезаписывает scripts/Makefile под текущий пайплайн (openbox + tint2 + jgmenu)."""
makefile = r"""# KernelOS — сборка образов (ISO + IMG) и всех компонентов XMD
# Работает на обычном Linux x86_64 (Debian/Ubuntu/Arch с gcc, make, python3-PIL).
# Всё собирается из исходников scripts/ и deb-кеша build/debs (558 пакетов).
#
# Основные цели:
#   make all        — всё: инструменты + rootfs + образы + zip
#   make tools      — восстановить сборочные инструменты из deb-кеша
#   make rootfs     — пересобрать корневую систему из deb-кеша
#   make kernel     — ядро 6.12.117 + модули + depmod
#   make fonts      — шрифт XYZKonpyuta: PSF2 (консоль) + xmd_font.h (fb) + pf2 (GRUB)
#   make assets     — обои 1280x800 + реальные GNU-иконки + кеши pixbuf/mime
#   make xmd        — xmd-fbsplash, xmd-fbpanic, xmd-run, xmd-wall, xmd-services
#   make config     — конфигурация: Openbox + tint2 + jgmenu + русский + юниты
#   make initramfs  — initrd.xz (busybox + модули + сплеш/panic)
#   make squash     — iso-root.squashfs
#   make grub-theme — тема GRUB (фон wallpaper, Ventoy-меню, pf2 XYZ)
#   make iso        — icelive.iso (BIOS GRUB + UEFI BBTK)
#   make img        — icelive.img (GPT: ESP + ROOT + XMDROOT)
#   make zip        — icelive.zip (ISO + IMG + README + скриншоты)
#   make src        — icelive-src.zip (исходники + Makefile + README)
#   make upload     — загрузить icelive.zip на gofile.io
#   make test       — QEMU-скриншоты: python3 scripts/shot2.py iso <dir> "t=20:x.png"

B      := /home/z/my-project/build
S      := /home/z/my-project/scripts
DL     := /home/z/my-project/download
CC     := gcc
CFLAGS := -O2
GTKDEV := $(B)/tools/gtk4dev
ROOTLIB := $(B)/rootfs/usr/lib/x86_64-linux-gnu
GTC    := $(B)/tools/bin/usr/bin/pkgconf
PIXFLAGS := $(shell PKG_CONFIG_LIBDIR="$(GTKDEV)/usr/lib/x86_64-linux-gnu/pkgconfig:$(GTKDEV)/usr/share/pkgconfig:$(GTKDEV)/usr/lib/pkgconfig" $(GTC) --cflags gdk-pixbuf-2.0 x11 2>/dev/null | sed 's|-I/usr/|-I$(GTKDEV)/usr/|g')
PIXLIBS  := $(shell PKG_CONFIG_LIBDIR="$(GTKDEV)/usr/lib/x86_64-linux-gnu/pkgconfig:$(GTKDEV)/usr/share/pkgconfig:$(GTKDEV)/usr/lib/pkgconfig" $(GTC) --libs gdk-pixbuf-2.0 x11 2>/dev/null)

.PHONY: all tools rootfs kernel fonts assets xmd config initramfs squash grub-theme iso img pack zip src upload test

all: tools rootfs kernel fonts assets xmd config initramfs squash grub-theme iso img pack zip

tools:
	bash $(S)/restore_tools.sh
	cd $(B) && dpkg-deb -x debs/pkgconf-bin_*.deb tools/bin

rootfs:
	bash $(S)/rebuild_rootfs.sh
	python3 $(S)/fix_symlinks.py

kernel:
	cd $(B) && dpkg-deb -x debs/linux-image-6.12.117+deb13-amd64_*.deb /tmp/limg && \
	  rm -rf rootfs/usr/lib/modules && mkdir -p rootfs/usr/lib/modules rootfs/boot && \
	  cp -a /tmp/limg/usr/lib/modules/6.12.117+deb13-amd64 rootfs/usr/lib/modules/ && \
	  cp /tmp/limg/boot/vmlinuz-6.12.117+deb13-amd64 rootfs/boot/ && \
	  LD_LIBRARY_PATH=$$PWD/tools/kmod/usr/lib/x86_64-linux-gnu \
	  tools/kmod/usr/sbin/depmod -b rootfs 6.12.117+deb13-amd64

fonts:
	python3 $(S)/make_fonts.py
	cd $(B) && tools/bin/usr/bin/grub-mkfont -s 16 -o grub-theme/XYZKonpyuta16.pf2 \
	  /home/z/my-project/upload/XYZKonpyutaALTFixed-Regular.otf || true

assets:
	mkdir -p $(B)/rootfs/usr/local/share/fonts
	cp -f /home/z/my-project/upload/XYZKonpyutaALTFixed-Regular.otf $(B)/rootfs/usr/local/share/fonts/
	python3 $(S)/make_wallpaper.py
	python3 $(S)/make_icons.py
	bash $(S)/make_pixbufcache.sh
	LD_LIBRARY_PATH=$(B)/rootfs/usr/lib/x86_64-linux-gnu \
	  XDG_DATA_DIRS=$(B)/rootfs/usr/share \
	  $(B)/rootfs/usr/bin/update-mime-database $(B)/rootfs/usr/share/mime || true
	fc-cache -f

xmd: xmd-fbsplash xmd-fbpanic libxmd xmd-run xmd-wall xmd-services

xmd-fbsplash:
	$(CC) $(CFLAGS) -static -I $(S)/xmd -I $(S)/bbtk $(S)/xmd/xmd-fbsplash.c -o $(B)/xmd-fbsplash

xmd-fbpanic:
	$(CC) $(CFLAGS) -static -I $(S)/xmd -I $(S)/bbtk $(S)/xmd/xmd-fbpanic.c -o $(B)/xmd-fbpanic

libxmd:
	mkdir -p $(B)/rootfs/usr/local/bin
	$(CC) $(CFLAGS) $(S)/xmd/libxmd.c $(S)/xmd/xmd-run.c -o $(B)/rootfs/usr/local/bin/xmd-run

xmd-run: libxmd

xmd-wall:
	$(CC) $(CFLAGS) $(PIXFLAGS) $(S)/xmd/xmd-wall.c -o $(B)/rootfs/usr/local/bin/xmd-wall \
	  -I $(S)/xmd $(PIXLIBS) -L$(GTKDEV)/usr/lib/x86_64-linux-gnu -lgmodule-2.0

xmd-services:
	$(CC) $(CFLAGS) $(PIXFLAGS) $(S)/xmd/xmd-services.c -o $(B)/rootfs/usr/bin/xmd-services \
	  -I $(S)/xmd $(PIXLIBS) -L$(GTKDEV)/usr/lib/x86_64-linux-gnu -lgmodule-2.0

config:
	bash $(S)/configure_rootfs.sh
	bash $(S)/install_xmd_config.sh

initramfs:
	bash $(S)/build_initramfs.sh
	python3 $(S)/mkinitramfs.py

squash:
	cd $(B) && PATH=$$PWD/tools/bin/usr/bin:$$PATH \
	  LD_LIBRARY_PATH=$$PWD/tools/bin/usr/lib/x86_64-linux-gnu \
	  tools/bin/usr/bin/mksquashfs rootfs iso-root.squashfs \
	  -comp xz -b 1M -Xdict-size 100% -noappend -all-root -quiet

grub-theme:
	python3 $(S)/make_grub_theme.py

iso:
	bash $(S)/build_iso.sh

img:
	bash $(S)/build_img.sh

zip:
	python3 $(S)/pack_zip.py

src:
	python3 $(S)/pack_sources.py

upload:
	python3 $(S)/upload_gofile.py

test:
	python3 $(S)/shot2.py iso /tmp/render "t=30:desktop.png" --kernel \
	  --append "quiet loglevel=0 console=ttyS0,115200n8" \
	  --marker OPENBOX-STARTED --sleep-after 30
"""
open("/home/z/my-project/scripts/Makefile", "w").write(makefile)
print("Makefile перезаписан (табуляции сохранены)")
