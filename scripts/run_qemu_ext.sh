#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 5
  # ext_ramdisk_image at 0x102c0
  echo "xp /4bx 0x102c0"
  sleep 1
  # ext_ramdisk_size at 0x102c8
  echo "xp /4bx 0x102c8"
  sleep 1
  # Also check the actual initrd location from -kernel
  echo "xp /8bx 0x7fe26000"
  sleep 1
  echo "quit"
) | timeout 15 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -kernel /home/z/my-project/download/kernelios-vmlinuz-lts \
  -initrd /home/z/my-project/download/kernelios-initramfs-small.cpio.gz \
  -append "console=ttyS0,115200 init=/init KERNEIOS=1" \
  -accel tcg -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_ext.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:" | head -10
