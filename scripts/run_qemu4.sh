#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/screen4.ppm /tmp/serial4.txt
(
  sleep 60
  echo "screendump /tmp/screen4.ppm"
  sleep 3
  echo "info registers"
  sleep 2
  echo "quit"
) | timeout 80 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -display none \
  -serial file:/tmp/serial4.txt -monitor stdio > /tmp/monitor4.txt 2>&1
echo "exit=$?"
echo "--- SERIAL ---"
cat /tmp/serial4.txt 2>/dev/null | head -100
echo "--- LAST REGS ---"
grep -A4 "EIP=" /tmp/monitor4.txt | head -8
echo "--- SCREEN ---"
ls -la /tmp/screen4.ppm 2>&1
