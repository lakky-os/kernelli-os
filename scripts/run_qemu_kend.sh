#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 15
  # Kernel ends at 0x100000 + 10945536 = 0x100000 + 0xa6da0 = 0x1a6da0
  echo "xp /16bx 0x1a6d90"
  sleep 1
  echo "xp /16bx 0x1a6da0"
  sleep 1
  echo "xp /16bx 0x1a6db0"
  sleep 1
  # Check if initrd at 0x40000000 is intact
  echo "xp /16bx 0x40000000"
  sleep 1
  # Check end of initrd
  echo "xp /16bx 0x401b99f0"
  sleep 1
  echo "quit"
) | timeout 25 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_ke.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:" | head -20
