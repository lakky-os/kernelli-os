#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 30
  # Check boot_params at 0x10000
  echo "xp /64bx 0x10000"
  sleep 1
  echo "xp /64bx 0x10020"
  sleep 1
  # Check at 0x10200 (setup start)
  echo "xp /32bx 0x10200"
  sleep 1
  # Check at 0x1FE (boot signature)
  echo "xp /4bx 0x101fe"
  sleep 1
  echo "info registers"
  sleep 1
  echo "quit"
) | timeout 50 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -serial file:/tmp/serial_bp.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:|^EIP=|^CS " | head -20
