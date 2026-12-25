#!/bin/bash
# test-qemu.sh — boot MyOS HDD, run wm, capture screenshots
# Usage: ./test-qemu.sh <image> <screenshot-prefix>
set -e
cd /home/z/my-project/download/os
export PATH="/home/z/my-project/tools/bin:$PATH"
export LD_LIBRARY_PATH=/home/z/my-project/tools/libs
export QEMU_MODULE_DIR=/tmp/qemu-mods

# Make sure modules are in place
mkdir -p /tmp/qemu-mods/accel
cp /home/z/my-project/tools/qemu-modules/accel-tcg-i386.so /tmp/qemu-mods/accel/

IMG="$1"
OUT="/home/z/my-project/download"
SHOT="${2:-myos-vesa-test}"

if [ -z "$IMG" ]; then
    echo "Usage: $0 <image> [screenshot-prefix]"
    exit 1
fi

if [ ! -f "$IMG" ]; then
    echo "Image $IMG not found"
    exit 1
fi

SHOTDIR=$(mktemp -d)

# Create the QEMU input file with monitor commands
INPUT=$(mktemp)
cat > "$INPUT" <<EOF
EOF

# Start QEMU, then send commands via stdin (monitor)
{
    sleep 6
    # Type "wm" + Enter to start the window manager
    echo "sendkey w"
    sleep 0.3
    echo "sendkey m"
    sleep 0.3
    echo "sendkey ret"
    # Let the wm run for 4 seconds
    sleep 4
    echo "screendump $SHOTDIR/s1.ppm"
    sleep 1
    # Move mouse around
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
    echo "mouse_move 600 200"
    sleep 1
    echo "screendump $SHOTDIR/s5.ppm"
    sleep 1
    echo "quit"
} | qemu-system-i386 -drive file="$IMG",format=raw,if=ide \
                    -boot c -m 32 \
                    -monitor stdio -display none \
                    -serial file:"$OUT/$SHOT.log" 2>&1 | grep -vE "^$" | tail -10

# Convert PPM screenshots to PNG using Python PIL
python3 - "$SHOTDIR" "$OUT" "$SHOT" <<'PYEOF'
import sys, os, glob
from PIL import Image
shotdir, outdir, shot = sys.argv[1:4]
ppm_files = sorted(glob.glob(os.path.join(shotdir, "*.ppm")))
for i, f in enumerate(ppm_files, 1):
    try:
        im = Image.open(f)
        out = os.path.join(outdir, "%s-s%d.png" % (shot, i))
        im.save(out)
        print("Saved", out, "size:", im.size)
    except Exception as e:
        print("Failed to convert", f, ":", e)
PYEOF

rm -rf "$SHOTDIR"
echo "Done. See $OUT/${SHOT}-*"
