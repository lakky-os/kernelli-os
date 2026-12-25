#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 15
  # Check setup at 0x10000 (boot sector)
  echo "xp /16bx 0x10000"
  sleep 1
  # Check setup at 0x10200 (setup sector 1 - should have eb 6a HdrS)
  echo "xp /16bx 0x10200"
  sleep 1
  # Check setup at 0x11000 (setup sector ~16)
  echo "xp /16bx 0x11000"
  sleep 1
  # Check setup at 0x14fe0 (last setup byte)
  echo "xp /16bx 0x14fe0"
  sleep 1
  # Check 0x15000 (first byte after setup - should be 0)
  echo "xp /16bx 0x15000"
  sleep 1
  echo "quit"
) | timeout 25 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_sc.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:" | head -20
