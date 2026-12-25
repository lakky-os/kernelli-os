#!/bin/bash
# test_boot.sh — загрузка icelive.iso в QEMU с serial-логом и замером времени до X-сессии.
# Использование: bash test_boot.sh bios|uefi [секунды]
MODE=${1:-bios}
MAX=${2:-240}
cd /home/z/my-project
Q=build/tools/qemu/usr/bin/qemu-system-x86_64
export LD_LIBRARY_PATH="$(pwd)/build/tools/qemu/usr/lib/x86_64-linux-gnu:$(pwd)/build/tools/qemu/lib/x86_64-linux-gnu"
LOG="build/boot-$MODE.log"
QSHARE="$(pwd)/build/tools/qemu/usr/share"
rm -f "$LOG"
ARGS=(-m 2048 -smp 2 -vga std -cdrom build/icelive.iso -boot d
      -serial file:"$LOG" -monitor none -no-reboot -display none
      -L "$QSHARE/qemu" -L "$QSHARE/seabios"
      -netdev user,id=n0 -device e1000,netdev=n0)
if [ "$MODE" = "uefi" ]; then
  OVMF=build/tools/ovmf/usr/share/OVMF/OVMF_CODE_4M.fd
  [ -f "$OVMF" ] || { echo "нет OVMF"; exit 1; }
  cp build/tools/ovmf/usr/share/OVMF/OVMF_VARS_4M.fd /tmp/ovmf-vars.fd 2>/dev/null
  ARGS+=(-drive if=pflash,format=raw,readonly=on,file="$OVMF"
         -drive if=pflash,format=raw,file=/tmp/ovmf-vars.fd)
fi
echo "=== тест загрузки ($MODE), максимум $MAX сек ==="
T0=$(date +%s)
"$Q" "${ARGS[@]}" &
QPID=$!
FOUND=""
while [ $(( $(date +%s) - T0 )) -lt "$MAX" ]; do
  sleep 5
  if grep -qs "OPENBOX-STARTED" "$LOG"; then
    T1=$(date +%s)
    FOUND="X-сессия стартовала за $(( T1 - T0 )) сек"
    break
  fi
  if ! kill -0 $QPID 2>/dev/null; then break; fi
done
if kill -0 $QPID 2>/dev/null; then kill $QPID 2>/dev/null; wait $QPID 2>/dev/null; fi
echo "$FOUND"
echo "=== последние строки serial-лога ==="
tail -12 "$LOG"
