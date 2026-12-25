#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/screenshot_full.ppm /tmp/serial_full.txt
(
  sleep 90
  echo "screendump /tmp/screenshot_full.ppm"
  sleep 3
  echo "quit"
) | timeout 100 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -serial file:/tmp/serial_full.txt -monitor stdio > /tmp/monitor_full.txt 2>&1
echo "exit=$?"
echo "--- SERIAL ---"
head -200 /tmp/serial_full.txt 2>/dev/null
echo "--- SCREEN ---"
ls -la /tmp/screenshot_full.ppm 2>&1
