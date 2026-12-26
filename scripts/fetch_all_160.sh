#!/bin/bash
# fetch_all_160.sh — докачка всех deb для Kernelli OS 1.6.0 (после сброса песочницы)
set -e
cd /home/z/my-project
S=/home/z/my-project/kernelli-os/scripts
for m in full kernel media ru tools qemu_full vlcl10n 160; do
  echo "=== manifest_$m ==="
  python3 "$S/fetch_debs.py" "$S/manifest_$m.txt" --include-installed 2>&1 | tail -3
done
echo "=== ГОТОВО ==="
ls /home/z/my-project/build/debs/*.deb | wc -l
