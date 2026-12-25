#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 5
  # Search for "nokaslr" at various addresses
  for addr in 0x100000 0x200000 0x1fe0000 0x7fe0000 0x7ff0000 0x7ffe0000 0x7fff0000; do
    echo "xp /8bx $addr"
    sleep 0.5
  done
  echo "quit"
) | timeout 15 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -kernel /home/z/my-project/download/kernelios-vmlinuz-lts \
  -initrd /home/z/my-project/download/kernelios-initramfs-small.cpio.gz \
  -append "nokaslr console=ttyS0,115200 init=/init KERNEIOS=1" \
  -accel tcg -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_search.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:" | head -20
