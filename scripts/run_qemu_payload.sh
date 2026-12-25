#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 15
  # Check payload at 0x1002c4
  echo "xp /8bx 0x1002c4"
  sleep 1
  # Check what the decompressor is doing - where is it stuck?
  # RIP = 0x100025a, but that's zeros
  # Let me check the stack to see return addresses
  echo "xp /16bx 0x1028640"
  sleep 1
  echo "xp /16bx 0x1028650"
  sleep 1
  echo "info registers"
  sleep 1
  echo "quit"
) | timeout 25 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_pl.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:|^RIP=|^RSP=" | head -20
