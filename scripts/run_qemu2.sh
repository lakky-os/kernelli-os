#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/screen2.ppm /tmp/monitor2.txt
(
  sleep 15
  echo "screendump /tmp/screen2.ppm"
  sleep 2
  echo "info registers"
  sleep 1
  echo "quit"
) | timeout 25 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 512 \
  -display none \
  -serial file:/tmp/serial2.txt -monitor stdio > /tmp/monitor2.txt 2>&1
echo "exit=$?"
echo "--- SERIAL ---"
cat /tmp/serial2.txt 2>/dev/null | head -80
echo "--- SCREEN ---"
ls -la /tmp/screen2.ppm 2>&1
