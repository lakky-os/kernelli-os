#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/serial_l4.txt /tmp/screenshot_l4.ppm
(
  sleep 110
  echo "screendump /tmp/screenshot_l4.ppm"
  sleep 3
  echo "info registers"
  sleep 2
  echo "quit"
) | timeout 120 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -serial file:/tmp/serial_l4.txt -monitor stdio > /tmp/monitor_l4.txt 2>&1
echo "exit=$?"
echo "--- SERIAL ---"
head -300 /tmp/serial_l4.txt 2>/dev/null
echo "--- REGS ---"
grep -A4 "EIP=" /tmp/monitor_l4.txt | head -8
echo "--- SCREEN ---"
ls -la /tmp/screenshot_l4.ppm 2>&1
