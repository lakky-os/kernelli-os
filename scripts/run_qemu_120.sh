#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/screenshot_120.ppm /tmp/serial_120.txt
(
  sleep 110
  echo "screendump /tmp/screenshot_120.ppm"
  sleep 3
  echo "info registers"
  sleep 2
  echo "quit"
) | timeout 119 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -serial file:/tmp/serial_120.txt -monitor stdio > /tmp/monitor_120.txt 2>&1
echo "exit=$?"
echo "--- SERIAL ---"
head -100 /tmp/serial_120.txt 2>/dev/null
echo "--- LAST REGS ---"
grep -A4 "EIP=" /tmp/monitor_120.txt | head -8
echo "--- SCREEN ---"
ls -la /tmp/screenshot_120.ppm 2>&1
