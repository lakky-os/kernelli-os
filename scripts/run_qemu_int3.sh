#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/qemu_int3.log
timeout 30 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -no-reboot \
  -d cpu_reset,int \
  -D /tmp/qemu_int3.log \
  -serial file:/tmp/serial_int3.txt -monitor none \
  > /dev/null 2>&1
echo "--- INT LOG (exceptions only) ---"
grep -E "check_exception|Triple|v=0[0-9a-f] " /tmp/qemu_int3.log 2>&1 | head -20
echo "--- SERIAL ---"
head -100 /tmp/serial_int3.txt 2>&1
