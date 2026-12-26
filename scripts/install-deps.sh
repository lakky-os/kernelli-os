#!/bin/bash
# install-deps.sh — установить зависимости ХОСТА для сборки Kernelli OS.
# Поддерживает Debian/Ubuntu (apt), Fedora/RHEL (dnf/yum), Arch (pacman),
# openSUSE (zypper), Alpine (apk). Запускается как `make deps` или вручную.
set -e
have() { command -v "$1" >/dev/null 2>&1; }

PKGS_COMMON="curl ca-certificates wget file xz zstd cpio"

if have apt-get; then
  echo ">> Debian/Ubuntu: apt-get install"
  sudo apt-get update -y
  sudo apt-get install -y build-essential python3 python3-pil dpkg-dev \
                          $PKGS_COMMON qemu-system-x86 mtools
elif have dnf; then
  echo ">> Fedora/RHEL: dnf install"
  sudo dnf install -y gcc make python3 python3-pillow dpkg perl $PKGS_COMMON qemu-system-x86 mtools
elif have yum; then
  echo ">> RHEL: yum install"
  sudo yum install -y gcc make python3 python3-pillow dpkg $PKGS_COMMON qemu-system-x86 mtools
elif have pacman; then
  echo ">> Arch: pacman -S"
  sudo pacman -S --needed --noconfirm base-devel python python-pillow dpkg $PKGS_COMMON qemu-desktop mtools
elif have zypper; then
  echo ">> openSUSE: zypper install"
  sudo zypper install -y gcc make python3 python3-Pillow dpkg $PKGS_COMMON qemu-x86 mtools
elif have apk; then
  echo ">> Alpine: apk add"
  sudo apk add build-base python3 py3-pillow dpkg $PKGS_COMMON qemu-system-x86_64 mtools
else
  echo "!! Не найден пакетный менеджер (apt/dnf/pacman/zypper/apk)."
  echo "   Установите вручную: gcc make python3 python3-pil dpkg curl cpio xz zstd"
  exit 1
fi

echo ">> Проверка:"
for c in gcc make python3 dpkg-deb curl cpio; do
  if have "$c"; then echo "   OK  $c"; else echo "   НЕТ $c (обязательно!)"; fi
done
python3 -c "import PIL" 2>/dev/null && echo "   OK  PIL" || echo "   НЕТ PIL (python3-pil / python3-pillow)"
echo ">> Зависимости хоста готовы."
