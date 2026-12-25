#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/qemu_int.log
timeout 30 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -no-reboot \
  -d cpu_reset,int \
  -D /tmp/qemu_int.log \
  -serial file:/tmp/serial_int.txt -monitor none \
  > /dev/null 2>&1
echo "exit=$?"
echo "--- INT LOG (last 80 lines) ---"
tail -80 /tmp/qemu_int.log 2>&1
echo "--- SERIAL ---"
head -50 /tmp/serial_int.txt 2>&1
