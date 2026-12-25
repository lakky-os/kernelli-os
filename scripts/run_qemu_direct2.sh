#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/serial_d2.txt
(
  sleep 90
  echo "quit"
) | timeout 95 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -kernel /home/z/my-project/download/kernelios-vmlinuz-lts \
  -initrd /home/z/my-project/download/kernelios-initramfs-small.cpio.gz \
  -append "console=ttyS0,115200 init=/init root=/dev/ram0 rw KERNEIOS=1" \
  -accel tcg -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_d2.txt -monitor stdio > /tmp/monitor_d2.txt 2>&1
echo "exit=$?"
echo "--- SERIAL (last 100 lines) ---"
tail -100 /tmp/serial_d2.txt 2>/dev/null
