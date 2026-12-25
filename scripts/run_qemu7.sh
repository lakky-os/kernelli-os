#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 5
  echo "xp /32bx 0x7c00"
  sleep 1
  echo "xp /32bx 0x10000"
  sleep 1
  echo "xp /32bx 0x10200"
  sleep 1
  echo "xp /32bx 0x100000"
  sleep 1
  echo "info registers"
  sleep 1
  echo "quit"
) | timeout 20 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -display none \
  -serial file:/tmp/serial7.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:|^EIP=|^CS " | head -30
echo "---SERIAL---"
cat /tmp/serial7.txt 2>/dev/null | head -50