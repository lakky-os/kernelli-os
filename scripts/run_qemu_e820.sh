#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 10
  # e820 map is at boot_params offset 0x2d0 (struct boot_params.e820_map)
  # That's linear 0x102d0
  # Each entry is 20 bytes: addr(8) + size(8) + type(4)
  # Up to 128 entries
  echo "xp /40bx 0x102d0"
  sleep 1
  # Also check e820_entries count at offset 0x1e8
  echo "xp /1bx 0x101e8"
  sleep 1
  echo "quit"
) | timeout 20 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_e820.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:" | head -10
