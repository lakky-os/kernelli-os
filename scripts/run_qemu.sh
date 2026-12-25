#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
timeout 20 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 512 -display none -serial stdio -monitor none > /tmp/qemu_out.txt 2>&1
echo "exit=$?"
echo "--- OUTPUT ---"
head -100 /tmp/qemu_out.txt
echo "--- END ---"
