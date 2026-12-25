#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/serial_kt.txt
(
  sleep 30
  echo "quit"
) | timeout 35 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -kernel /home/z/my-project/download/kernelios-vmlinuz-lts \
  -initrd /home/z/my-project/download/kernelios-initramfs-small.cpio.gz \
  -append "nokaslr console=ttyS0,115200 console=tty0 init=/init root=/dev/ram0 rw KERNEIOS=1" \
  -accel tcg -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_kt.txt -monitor stdio > /tmp/monitor_kt.txt 2>&1
echo "exit=$?"
echo "--- SERIAL ---"
head -30 /tmp/serial_kt.txt 2>/dev/null
echo "--- check RIP ---"
grep -A8 "RIP=" /tmp/monitor_kt.txt | head -12
