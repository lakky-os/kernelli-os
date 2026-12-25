#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 10
  echo "info registers"
  sleep 1
  # Try to inspect segment registers
  echo "xp /16bx 0x14678"
  sleep 1
  echo "quit"
) | timeout 20 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -serial file:/tmp/serial_ds.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:|^EIP=|^DS |^ES |^CS |^SS |^GS |^FS |^CR0=" | head -20
