#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/screenshot_t.ppm /tmp/serial_t.txt
(
  sleep 60
  echo "screendump /tmp/screenshot_t.ppm"
  sleep 3
  echo "info registers"
  sleep 2
  echo "quit"
) | timeout 75 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -serial file:/tmp/serial_t.txt -monitor stdio > /tmp/monitor_t.txt 2>&1
echo "exit=$?"
echo "--- SERIAL ---"
head -200 /tmp/serial_t.txt 2>/dev/null
echo "--- LAST REGS ---"
grep -A4 "EIP=" /tmp/monitor_t.txt | head -8
echo "--- SCREEN ---"
ls -la /tmp/screenshot_t.ppm 2>&1
