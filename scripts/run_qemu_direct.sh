#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/serial_direct.txt /tmp/screenshot_direct.ppm
(
  sleep 60
  echo "screendump /tmp/screenshot_direct.ppm"
  sleep 3
  echo "info registers"
  sleep 2
  echo "quit"
) | timeout 75 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -kernel /home/z/my-project/download/kernelios-vmlinuz-lts \
  -initrd /home/z/my-project/download/kernelios-initramfs-small.cpio.gz \
  -append "console=ttyS0,115200 console=tty0 init=/init root=/dev/ram0 rw KERNEIOS=1" \
  -accel tcg -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_direct.txt -monitor stdio > /tmp/monitor_direct.txt 2>&1
echo "exit=$?"
echo "--- SERIAL ---"
head -300 /tmp/serial_direct.txt 2>/dev/null
echo "--- REGS ---"
grep -A8 "RIP=" /tmp/monitor_direct.txt | head -12
echo "--- SCREEN ---"
ls -la /tmp/screenshot_direct.ppm 2>&1
