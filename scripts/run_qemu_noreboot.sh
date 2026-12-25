#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/serial_nr.txt /tmp/screenshot_nr.ppm
(
  sleep 60
  echo "screendump /tmp/screenshot_nr.ppm"
  sleep 3
  echo "info registers"
  sleep 2
  echo "quit"
) | timeout 75 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_nr.txt -monitor stdio > /tmp/monitor_nr.txt 2>&1
echo "exit=$?"
echo "--- SERIAL ---"
head -200 /tmp/serial_nr.txt 2>/dev/null
echo "--- REGS ---"
grep -A8 "EIP=" /tmp/monitor_nr.txt | head -12
echo "--- SCREEN ---"
ls -la /tmp/screenshot_nr.ppm 2>&1
