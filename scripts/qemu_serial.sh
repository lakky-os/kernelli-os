#!/bin/bash
export PATH=/home/z/my-project/tools/bin:$PATH
export LD_LIBRARY_PATH=/home/z/my-project/tools/libs
export QEMU_MODULE_DIR=/home/z/my-project/tools/qemu-modules
cd /home/z/my-project/download/os
# Try with explicit chardev for serial
timeout 15 /home/z/my-project/tools/qemu-modules/qemu-system-i386 \
    -drive file=build/myos-hdd.img,format=raw,if=ide \
    -boot c -m 64 \
    -chardev stdio,id=ser0 -serial chardev:ser0 \
    -display none \
    -L /home/z/my-project/tools/qemu-bios
echo "exit=$?"
