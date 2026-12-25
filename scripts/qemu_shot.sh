#!/bin/bash
# Run QEMU, take a screenshot via the monitor, kill QEMU.
export PATH=/home/z/my-project/tools/bin:$PATH
export LD_LIBRARY_PATH=/home/z/my-project/tools/libs
export QEMU_MODULE_DIR=/home/z/my-project/tools/qemu-modules
cd /home/z/my-project/download/os
rm -f /tmp/shot.ppm
# Use a TCP monitor socket on localhost:55555
/home/z/my-project/tools/qemu-modules/qemu-system-i386 \
    -drive file=build/myos.img,format=raw,if=floppy \
    -boot a -m 32 -display none \
    -serial file:/tmp/ser.log \
    -monitor tcp:127.0.0.1:55555,server,nowait \
    -L /home/z/my-project/tools/qemu-bios &
QPID=$!
sleep 1
# Wait for the monitor to come up
exec 3<>/dev/tcp/127.0.0.1/55555
sleep 1
# Read banner
head -c 200 <&3 >/dev/null 2>&1
# Send mouse move commands to test cursor
echo "mouse_move 500 400" >&3
sleep 1
echo "mouse_move 600 300" >&3
sleep 1
echo "mouse_button 1" >&3
sleep 1
echo "mouse_button 0" >&3
sleep 1
# Take screenshot
echo "screendump /tmp/shot.ppm" >&3
sleep 3
echo "quit" >&3
sleep 1
exec 3>&-
kill -9 $QPID 2>/dev/null
wait 2>/dev/null
ls -la /tmp/shot.ppm 2>&1
