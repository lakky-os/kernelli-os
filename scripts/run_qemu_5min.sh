#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/screenshot_5min.ppm /tmp/serial_5min.txt
(
  sleep 300
  echo "screendump /tmp/screenshot_5min.ppm"
  sleep 5
  echo "quit"
) | timeout 320 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -serial file:/tmp/serial_5min.txt -monitor stdio > /tmp/monitor_5min.txt 2>&1
echo "exit=$?"
echo "--- SERIAL ---"
head -300 /tmp/serial_5min.txt 2>/dev/null
echo "--- SCREEN ---"
ls -la /tmp/screenshot_5min.ppm 2>&1
