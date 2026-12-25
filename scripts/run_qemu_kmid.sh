#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 15
  # Check kernel at various offsets
  echo "xp /8bx 0x100000"
  sleep 1
  echo "xp /8bx 0x110000"
  sleep 1
  echo "xp /8bx 0x120000"
  sleep 1
  echo "xp /8bx 0x130000"
  sleep 1
  echo "xp /8bx 0x140000"
  sleep 1
  echo "xp /8bx 0x150000"
  sleep 1
  echo "xp /8bx 0x160000"
  sleep 1
  echo "xp /8bx 0x170000"
  sleep 1
  echo "xp /8bx 0x180000"
  sleep 1
  echo "xp /8bx 0x190000"
  sleep 1
  echo "xp /8bx 0x1a0000"
  sleep 1
  echo "quit"
) | timeout 25 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -serial file:/tmp/serial_km.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:" | head -20
