#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/screenshot_final.ppm /tmp/serial_final.txt
(
  sleep 60
  echo "screendump /tmp/screenshot_final.ppm"
  sleep 3
  echo "info registers"
  sleep 2
  echo "quit"
) | timeout 80 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -serial file:/tmp/serial_final.txt -monitor stdio > /tmp/monitor_final.txt 2>&1
echo "exit=$?"
echo "--- SERIAL ---"
cat /tmp/serial_final.txt 2>/dev/null | head -200
echo "--- LAST REGS ---"
grep -A4 "EIP=" /tmp/monitor_final.txt | head -8
echo "--- SCREEN ---"
ls -la /tmp/screenshot_final.ppm 2>&1
