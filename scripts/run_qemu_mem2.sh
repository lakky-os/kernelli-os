#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 30
  # Check if kernel is at 0x100000 (still there?)
  echo "xp /16bx 0x100000"
  sleep 1
  # Check if kernel started decompressing
  echo "xp /16bx 0x200000"
  sleep 1
  # Check protected mode kernel area
  echo "xp /16bx 0x300000"
  sleep 1
  # Check initrd area at 0x40000000
  echo "xp /16bx 0x40000000"
  sleep 1
  echo "info registers"
  sleep 1
  echo "quit"
) | timeout 50 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -serial file:/tmp/serial_m.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:|^EIP=|^CS |^EAX=|^CR0=" | head -20
