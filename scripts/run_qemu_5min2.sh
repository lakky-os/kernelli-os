#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/serial_5m2.txt /tmp/screenshot_5m2.ppm
(
  sleep 280
  echo "screendump /tmp/screenshot_5m2.ppm"
  sleep 5
  echo "info registers"
  sleep 2
  echo "quit"
) | timeout 295 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_5m2.txt -monitor stdio > /tmp/monitor_5m2.txt 2>&1
echo "exit=$?"
echo "--- SERIAL ---"
head -500 /tmp/serial_5m2.txt 2>/dev/null
echo "--- REGS ---"
grep -A8 "RIP=" /tmp/monitor_5m2.txt | head -12
echo "--- SCREEN ---"
ls -la /tmp/screenshot_5m2.ppm 2>&1
