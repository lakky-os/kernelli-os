#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/screen5.ppm
(
  sleep 5
  # Dump memory at 0x10200 (start of setup entry)
  echo "xp /16bx 0x10200"
  sleep 1
  echo "xp /16bx 0x10254"
  sleep 1
  echo "xp /32bx 0x90000"
  sleep 1
  echo "xp /16bx 0x100000"
  sleep 1
  echo "xp /16bx 0x7c00"
  sleep 1
  echo "quit"
) | timeout 20 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -display none \
  -serial file:/tmp/serial5.txt -monitor stdio 2>&1 | grep -v "^$" | tail -30
echo "---"
ls /tmp/serial5.txt
cat /tmp/serial5.txt 2>/dev/null | head -30