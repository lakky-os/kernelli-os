#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 5
  # Check cmdline at various locations
  # 0x15000 (after setup)
  echo "xp /32bx 0x15000"
  sleep 1
  # 0x90000 (old default)
  echo "xp /32bx 0x90000"
  sleep 1
  # 0x99000
  echo "xp /32bx 0x99000"
  sleep 1
  # Check cmd_line_ptr
  echo "xp /4bx 0x1022c"
  sleep 1
  echo "quit"
) | timeout 15 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -kernel /home/z/my-project/download/kernelios-vmlinuz-lts \
  -initrd /home/z/my-project/download/kernelios-initramfs-small.cpio.gz \
  -append "nokaslr console=ttyS0,115200 init=/init KERNEIOS=1" \
  -accel tcg -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_kcl.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:" | head -10
