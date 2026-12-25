#!/bin/bash
# Test wm.bin in QEMU:
# 1. Start QEMU with VNC + serial port -> file + monitor stdio
# 2. Wait for shell
# 3. Send commands via monitor's `sendkey` (no, easier: write to serial?)
# Actually MyOS reads from PS/2 keyboard, not serial.
# We'll use QEMU monitor's sendkey command.
# But sendkey sends one scancode at a time, which is tedious.
# Better approach: use QEMU's `-serial mon:stdio` for monitor + use `sendkey`.
# Even better: just start QEMU, screenshot via VNC after a delay.
export PATH=/home/z/my-project/tools/bin:$PATH
export LD_LIBRARY_PATH=/home/z/my-project/tools/libs

cd /home/z/my-project/download/os

# Start QEMU in background with VNC
rm -f /tmp/qemu_wm.log
qemu-system-i386 \
    -drive file=build/myos-hdd.img,format=raw,if=ide \
    -boot c -m 32 \
    -display vnc=:42 \
    -monitor unix:/tmp/qemu-mon.sock,server,nowait \
    -serial file:/tmp/qemu_wm.log \
    -daemonize 2>&1 | head -5

echo "QEMU started, waiting 5s for boot..."
sleep 5

# Type `run wm.bin` via monitor sendkey
{
echo "sendkey r"
sleep 0.1
echo "sendkey u"
sleep 0.1
echo "sendkey n"
sleep 0.1
echo "sendkey space"
sleep 0.1
echo "sendkey w"
sleep 0.1
echo "sendkey m"
sleep 0.1
echo "sendkey dot"
sleep 0.1
echo "sendkey b"
sleep 0.1
echo "sendkey i"
sleep 0.1
echo "sendkey n"
sleep 0.1
echo "sendkey ret"
} | nc -U /tmp/qemu-mon.sock -q 5

echo "Commands sent, waiting 8s..."
sleep 8

# Take screenshot via VNC (use xwd then convert)
vncdotool -s :42 capture /tmp/wm_screen.png 2>&1 || \
    (echo "vncdotool failed, trying alternative..."; \
     apt list --installed 2>/dev/null | grep vnc)

# Or use QEMU monitor's screendump
echo "screendump /tmp/wm_screen.ppm" | nc -U /tmp/qemu-mon.sock -q 3

# Convert PPM to PNG if needed
if [ -f /tmp/wm_screen.ppm ]; then
    convert /tmp/wm_screen.ppm /tmp/wm_screen.png 2>/dev/null || \
    pnmtopng /tmp/wm_screen.ppm > /tmp/wm_screen.png 2>/dev/null || \
    cp /tmp/wm_screen.ppm /tmp/wm_screen.ppm
    echo "Screenshot saved"
fi

# Check serial log
echo "---SERIAL LOG---"
cat /tmp/qemu_wm.log | head -50

# Kill QEMU
echo "quit" | nc -U /tmp/qemu-mon.sock -q 2 2>/dev/null
echo "QEMU stopped"
