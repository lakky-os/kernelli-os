#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
# Variables (relative to load addr 0x7C00):
#   boot_drive    = 0x7C00 + 0x498 = 0x8098
#   setup_sects   = 0x7C00 + 0x499 = 0x8099
#   setup_bytes   = 0x7C00 + 0x49A = 0x809A
#   setup_cd_sects= 0x7C00 + 0x49C = 0x809C
#   setup_remaining=0x7C00 + 0x49E = 0x809E
#   cur_lba       = 0x7C00 + 0x4A0 = 0x80A0
#   cur_dest_off  = 0x7C00 + 0x4A4 = 0x80A4
#   pm_bytes_left = 0x7C00 + 0x4A6 = 0x80A6
#   pm_dest       = 0x7C00 + 0x4AA = 0x80AA
(
  sleep 5
  echo "xp /16bx 0x8098"
  sleep 1
  echo "xp /32bx 0x10000"
  sleep 1
  echo "xp /32bx 0x10800"
  sleep 1
  echo "xp /32bx 0x100000"
  sleep 1
  echo "xp /32bx 0x1000000"
  sleep 1
  echo "info registers"
  sleep 1
  echo "quit"
) | timeout 25 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -display none \
  -serial file:/tmp/serial8.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:|^EIP=|^CS |^EAX=" | head -30
echo "---SERIAL---"
cat /tmp/serial8.txt 2>/dev/null | head -50