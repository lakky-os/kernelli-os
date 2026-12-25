#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 30
  # Check what's at RIP=0x100025a
  echo "xp /32bx 0x100025a"
  sleep 1
  # Also check surrounding code
  echo "xp /32bx 0x1000240"
  sleep 1
  echo "xp /32bx 0x1000280"
  sleep 1
  echo "info registers"
  sleep 1
  echo "quit"
) | timeout 45 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_rip.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:|^RIP=|^RAX=|^RBX=|^RCX=|^RDX=" | head -20
