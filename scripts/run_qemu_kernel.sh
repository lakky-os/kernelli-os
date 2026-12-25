#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 30
  echo "xp /16bx 0x100000"
  sleep 1
  echo "xp /16bx 0x100100"
  sleep 1
  echo "xp /16bx 0x100200"
  sleep 1
  # Check if kernel relocated to pref_address 0x1000000
  echo "xp /16bx 0x1000000"
  sleep 1
  echo "xp /16bx 0x100025a"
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
  -serial file:/tmp/serial_k.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:|^RIP=|^CR0=|^CR3=" | head -20
