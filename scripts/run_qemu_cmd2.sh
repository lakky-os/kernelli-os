#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 15
  # Check cmd_line_ptr
  echo "xp /4bx 0x1022c"
  sleep 1
  # Check cmdline at 0x7f88 (or wherever it is)
  echo "xp /64bx 0x7f80"
  sleep 1
  echo "quit"
) | timeout 25 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_cmd2.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:" | head -10
