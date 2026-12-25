#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 30
  # boot_params at 0x10000
  # ramdisk_image at 0x10218
  echo "xp /4bx 0x10218"
  sleep 1
  # ramdisk_size at 0x1021c
  echo "xp /4bx 0x1021c"
  sleep 1
  # loadflags at 0x10210
  echo "xp /1bx 0x10210"
  sleep 1
  # cmd_line_ptr at 0x1022c
  echo "xp /4bx 0x1022c"
  sleep 1
  # ramdisk_max at 0x10230
  echo "xp /4bx 0x10230"
  sleep 1
  # Check initrd at 0x40000000
  echo "xp /8bx 0x40000000"
  sleep 1
  # Check kernel at 0x100000
  echo "xp /8bx 0x100000"
  sleep 1
  echo "info registers"
  sleep 1
  echo "quit"
) | timeout 50 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_bp2.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:|^RIP=|^RAX=|^CR0=" | head -20
