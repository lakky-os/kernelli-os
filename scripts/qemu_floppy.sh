#!/bin/bash
export PATH=/home/z/my-project/tools/bin:$PATH
export LD_LIBRARY_PATH=/home/z/my-project/tools/libs
export QEMU_MODULE_DIR=/home/z/my-project/tools/qemu-modules
cd /home/z/my-project/download/os
# Boot from FLOPPY (more reliable - FAT12 boot sector we know works)
timeout 15 /home/z/my-project/tools/qemu-modules/qemu-system-i386 \
    -drive file=build/myos.img,format=raw,if=floppy \
    -boot a -m 32 \
    -serial stdio \
    -display none \
    -L /home/z/my-project/tools/qemu-bios
echo "exit=$?"
