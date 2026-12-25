#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/screen3.ppm /tmp/serial3.txt
(
  sleep 30
  echo "screendump /tmp/screen3.ppm"
  sleep 2
  echo "info registers"
  sleep 1
  echo "quit"
) | timeout 45 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 1024 \
  -display none \
  -serial file:/tmp/serial3.txt -monitor stdio > /tmp/monitor3.txt 2>&1
echo "exit=$?"
echo "--- SERIAL ---"
cat /tmp/serial3.txt 2>/dev/null | head -100
echo "--- REGISTERS ---"
grep -A30 "info registers" /tmp/monitor3.txt | head -40
echo "--- SCREEN ---"
ls -la /tmp/screen3.ppm 2>&1
