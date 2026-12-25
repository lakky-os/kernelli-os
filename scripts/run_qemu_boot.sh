#!/bin/bash
export PATH=/home/z/my-project/tools/bin:$PATH
export LD_LIBRARY_PATH=/home/z/my-project/tools/libs
export QEMU_MODULE_DIR=/home/z/my-project/tools/qemu-modules
cd /home/z/my-project/download/os
timeout 20 /home/z/my-project/tools/qemu-modules/qemu-system-i386 \
    -drive file=build/myos-hdd.img,format=raw,if=ide \
    -boot c -m 32 -display none -serial stdio \
    -L /home/z/my-project/tools/qemu-bios
echo "exit=$?"
