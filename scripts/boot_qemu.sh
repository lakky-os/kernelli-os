#!/bin/bash
# boot_qemu.sh — фоновый запуск icelive в QEMU с QMP для интерактивных тестов.
# Использование: boot_qemu.sh bios|uefi iso [MEDIA]
#   KERNELLI_BUILD=<путь к build>  — рабочая папка (по умолчанию <репо>/build)
ROOT_GUESS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
B="${KERNELLI_BUILD:-$ROOT_GUESS/build}"
FW=${1:-bios}
MEDIA=${2:-iso}
Q=$B/tools/qemu/usr/bin/qemu-system-x86_64
export LD_LIBRARY_PATH="$B/tools/qemu/usr/lib/x86_64-linux-gnu:$B/tools/qemu/lib/x86_64-linux-gnu"
LOG="$B/boot-test-$FW.log"
rm -f "$LOG" /tmp/qmp.sock /tmp/bootflag
ARGS=(-m 2048 -smp 2 -vga std -display none -monitor none -no-reboot
      -serial "file:$LOG" -qmp "unix:/tmp/qmp.sock,server,nowait"
      -usb -device usb-tablet
      -audiodev wav,id=snd0,path=/tmp/qemu-audio2.wav
      -device intel-hda -device hda-duplex,audiodev=snd0
      -L "$B/tools/qemu/usr/share/qemu" -L "$B/tools/qemu/usr/share/seabios"
      -netdev user,id=n0 -device e1000,netdev=n0)
if [ "$MEDIA" = "iso" ]; then
  ARGS+=(-cdrom "$B/icelive.iso" -boot d)
else
  ARGS+=(-drive "file=$B/icelive.img,format=raw,if=ide")
fi
if [ "$FW" = "uefi" ]; then
  mkdir -p "$B/ovf"
  cp -f "$B/tools/qemu/usr/share/OVMF/OVMF_CODE_4M.fd" "$B/ovf/CODE.fd"
  cp -f "$B/tools/qemu/usr/share/OVMF/OVMF_VARS_4M.fd" "$B/ovf/VARS.fd"
  ARGS+=(-drive "if=pflash,format=raw,readonly=on,file=$B/ovf/CODE.fd"
         -drive "if=pflash,format=raw,file=$B/ovf/VARS.fd")
fi
nohup "$Q" "${ARGS[@]}" >/tmp/qemu-stdout.log 2>&1 &
echo "QEMU PID $! (fw=$FW media=$MEDIA, лог: $LOG)"
