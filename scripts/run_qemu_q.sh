#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/serial_q.txt /tmp/screenshot_q.ppm
(
  sleep 45
  echo "screendump /tmp/screenshot_q.ppm"
  sleep 3
  echo "info registers"
  sleep 2
  echo "quit"
) | timeout 60 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -serial file:/tmp/serial_q.txt -monitor stdio > /tmp/monitor_q.txt 2>&1
echo "exit=$?"
echo "--- SERIAL ---"
head -100 /tmp/serial_q.txt 2>/dev/null
echo "--- REGS ---"
grep -A4 "EIP=" /tmp/monitor_q.txt | head -8
echo "--- SCREEN ---"
ls -la /tmp/screenshot_q.ppm 2>&1
