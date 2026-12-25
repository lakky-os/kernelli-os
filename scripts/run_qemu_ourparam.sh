#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 10
  echo "xp /1bx 0x10210"
  sleep 1
  echo "xp /4bx 0x10218"
  sleep 1
  echo "xp /4bx 0x1021c"
  sleep 1
  echo "xp /2bx 0x10224"
  sleep 1
  echo "xp /4bx 0x1022c"
  sleep 1
  echo "xp /4bx 0x10230"
  sleep 1
  echo "quit"
) | timeout 20 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_op.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:" | head -10
