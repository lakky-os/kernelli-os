#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/serial_3g.txt /tmp/screenshot_3g.ppm
(
  sleep 60
  echo "screendump /tmp/screenshot_3g.ppm"
  sleep 3
  echo "info registers"
  sleep 2
  echo "quit"
) | timeout 75 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 3072 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_3g.txt -monitor stdio > /tmp/monitor_3g.txt 2>&1
echo "exit=$?"
echo "--- SERIAL ---"
head -100 /tmp/serial_3g.txt 2>/dev/null
echo "--- REGS ---"
grep -A8 "RIP=" /tmp/monitor_3g.txt | head -12
