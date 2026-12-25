#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 15
  # Dump kernel at 0x100000 (first 64 bytes)
  echo "xp /64bx 0x100000"
  sleep 1
  # Dump at 0x100100
  echo "xp /64bx 0x100100"
  sleep 1
  # Dump at 0x100200
  echo "xp /64bx 0x100200"
  sleep 1
  echo "quit"
) | timeout 25 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_v.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:" | head -20
