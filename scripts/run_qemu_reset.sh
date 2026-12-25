#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
rm -f /tmp/qemu_reset.log
timeout 30 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -no-reboot \
  -d cpu_reset \
  -serial file:/tmp/serial_rst.txt -monitor none \
  > /tmp/qemu_reset.log 2>&1
echo "exit=$?"
echo "--- RESET LOG ---"
head -50 /tmp/qemu_reset.log
echo "--- SERIAL ---"
head -50 /tmp/serial_rst.txt
