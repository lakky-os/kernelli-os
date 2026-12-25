#!/bin/bash
# test-vesa.sh — boot MyOS HDD, run wm, capture screenshots
set -e
cd /home/z/my-project/download/os
export PATH="/home/z/my-project/tools/bin:$PATH"

IMG=build/myos-hdd.img
OUT=/home/z/my-project/download
SHOT="${1:-myos-vesa-blue}"

if [ ! -f "$IMG" ]; then
    make image-hdd
fi

SHOTDIR=$(mktemp -d)

# Drive the QEMU monitor with commands:
{
    # Wait for OS to fully boot
    sleep 8
    # Type "wm" + Enter
    echo "sendkey w"
    sleep 0.2
    echo "sendkey m"
    sleep 0.2
    echo "sendkey ret"
    # Let wm run for 4 seconds
    sleep 4
    echo "screendump $SHOTDIR/s1.ppm"
    sleep 1
    # Move mouse around to test cursor
    echo "mouse_move 200 100"
    sleep 1
    echo "screendump $SHOTDIR/s2.ppm"
    sleep 1
    echo "mouse_move 500 300"
    sleep 1
    echo "screendump $SHOTDIR/s3.ppm"
    sleep 1
    echo "mouse_move 100 400"
    sleep 1
    echo "screendump $SHOTDIR/s4.ppm"
    sleep 1
    echo "quit"
} | qemu-system-i386 -drive file="$IMG",format=raw,if=ide \
                    -boot c -m 32 \
                    -monitor stdio -display none -serial file:"$OUT/$SHOT.log" 2>&1 | tail -40 || true

# Convert PPM screenshots to PNG using Python PIL
python3 - <<PYEOF
from PIL import Image
import os, glob
ppm_files = sorted(glob.glob(os.path.join("$SHOTDIR", "*.ppm")))
for i, f in enumerate(ppm_files, 1):
    try:
        im = Image.open(f)
        out = os.path.join("$OUT", "${SHOT}-s%d.png" % i)
        im.save(out)
        print("Saved", out, "size:", im.size)
    except Exception as e:
        print("Failed to convert", f, ":", e)
PYEOF

rm -rf "$SHOTDIR"
echo "Done. See $OUT/${SHOT}-*"
