#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 5
  # Check if kernel is at 0x1000 (low) or 0x100000 (high)
  echo "xp /8bx 0x1000"
  sleep 1
  echo "xp /8bx 0x100000"
  sleep 1
  # Check setup at 0x10000 or 0x90000
  echo "xp /8bx 0x10000"
  sleep 1
  echo "xp /8bx 0x90000"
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
  -serial file:/tmp/serial_kl.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:" | head -10
