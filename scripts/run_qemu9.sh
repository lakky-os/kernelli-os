#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 5
  # Dump full variable area: 0x8098 .. 0x80B8 (32 bytes)
  echo "xp /32bx 0x8098"
  sleep 1
  # Dump pm_dest explicitly (4 bytes at 0x80AA)
  echo "xp /8bx 0x80aa"
  sleep 1
  # Check kernel location: 0x100000
  echo "xp /16bx 0x100000"
  sleep 1
  # Check 0x20000 (buffer - what was last read)
  echo "xp /16bx 0x20000"
  sleep 1
  echo "info registers"
  sleep 1
  echo "quit"
) | timeout 25 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -display none \
  -serial file:/tmp/serial9.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:|^EIP=|^CS |^EAX=|^EDI=|^EBX=" | head -20
echo "---SERIAL---"
cat /tmp/serial9.txt 2>/dev/null | head -30