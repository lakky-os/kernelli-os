#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/screen.ppm /tmp/monitor.txt
# Run qemu with monitor on stdio, send commands via here-doc
(
  sleep 8
  echo "screendump /tmp/screen.ppm"
  echo "info registers"
  sleep 2
  echo "quit"
) | timeout 20 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 512 \
  -display none \
  -serial null -monitor stdio > /tmp/monitor.txt 2>&1
echo "exit=$?"
echo "--- MONITOR ---"
cat /tmp/monitor.txt | head -80
echo "--- SCREEN ---"
ls -la /tmp/screen.ppm 2>&1
