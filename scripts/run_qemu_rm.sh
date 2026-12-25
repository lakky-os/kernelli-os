#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 8
  # Check boot_params fields
  # loadflags at 0x10210
  echo "xp /4bx 0x10210"
  sleep 1
  # ramdisk_image at 0x10218
  echo "xp /4bx 0x10218"
  sleep 1
  # ramdisk_size at 0x1021c
  echo "xp /4bx 0x1021c"
  sleep 1
  # heap_end_ptr at 0x10224
  echo "xp /2bx 0x10224"
  sleep 1
  # cmd_line_ptr at 0x1022c
  echo "xp /4bx 0x1022c"
  sleep 1
  # ramdisk_max at 0x10230
  echo "xp /4bx 0x10230"
  sleep 1
  # cmdline_size at 0x10238
  echo "xp /4bx 0x10238"
  sleep 1
  # Check cmdline itself
  echo "xp /32bx 0x7e00"
  sleep 1
  echo "quit"
) | timeout 20 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -serial file:/tmp/serial_rm.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:" | head -20
