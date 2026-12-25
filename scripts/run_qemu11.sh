#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 5
  # Dump 0x10200..0x10210 (where setup entry should be)
  echo "xp /16bx 0x10200"
  sleep 1
  # Dump 0x10260..0x10280 (where setup_entry might be after jmp +0x6A)
  echo "xp /32bx 0x10260"
  sleep 1
  # Dump stack
  echo "xp /16bx 0x1fbf0"
  sleep 1
  echo "info registers"
  sleep 1
  echo "quit"
) | timeout 20 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -display none \
  -serial file:/tmp/serial11.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:|^EIP=|^CS |^EAX=|^ESP=|^EBX=" | head -20
echo "---SERIAL---"
cat /tmp/serial11.txt 2>/dev/null | head -50