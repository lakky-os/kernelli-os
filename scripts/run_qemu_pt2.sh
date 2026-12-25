#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 30
  # PML4 at 0x329c000
  echo "xp /8bx 0x329c000"
  sleep 1
  # PDPT at 0x329d000 (from PML4[0])
  echo "xp /8bx 0x329d000"
  sleep 1
  # PD at 0x329e000 (following chain)
  echo "xp /8bx 0x329e000"
  sleep 1
  # Check the actual physical memory where 0x100025a maps to
  # In identity mapping, 0x100025a = physical 0x100025a
  # But we see zeros there!
  # Maybe the kernel is running but QEMU can't read the address?
  # Let me try reading from the kernel's perspective using 'info mem'
  echo "info mem"
  sleep 1
  echo "info tlb"
  sleep 1
  echo "quit"
) | timeout 45 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_pt2.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:|^[0-9a-f]{16} |^RIP=|TLB" | head -30
