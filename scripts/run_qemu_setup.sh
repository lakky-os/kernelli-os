#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 8
  # Dump 0x10000 (boot sector start)
  echo "xp /16bx 0x10000"
  sleep 1
  # Dump 0x10200 (setup sector 1 start - should have eb 6a HdrS)
  echo "xp /16bx 0x10200"
  sleep 1
  # Dump 0x11000 (should be setup sector 16 or so)
  echo "xp /16bx 0x11000"
  sleep 1
  # Dump 0x14FE0 (last setup sector - should end at 0x15000)
  echo "xp /16bx 0x14fe0"
  sleep 1
  # Dump 0x15000 (first byte after setup - protected mode kernel start)
  echo "xp /16bx 0x15000"
  sleep 1
  echo "info registers"
  sleep 1
  echo "quit"
) | timeout 20 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -serial file:/tmp/serial_setup.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:|^EIP=|^CS " | head -20
