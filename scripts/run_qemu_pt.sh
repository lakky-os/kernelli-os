#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 30
  # CR3=0x329c000 - check page tables
  echo "xp /8bx 0x329c000"
  sleep 1
  # Check PML4 entry 0 (first 512GB)
  echo "xp /8bx 0x329c000"
  sleep 1
  # Follow the page table chain
  # First, read PML4[0]
  echo "xp /8bx 0x329c000"
  sleep 1
  # Check if maybe the kernel is at 0xffffffff81000000 (kernel virtual address)
  echo "xp /16bx 0xffffffff81000000"
  sleep 1
  # Check 0xffffffff8100025a (where RIP might actually be)
  echo "xp /16bx 0xffffffff8100025a"
  sleep 1
  echo "info registers"
  sleep 1
  echo "quit"
) | timeout 45 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -cdrom /home/z/my-project/download/kernelios.iso \
  -accel tcg -boot d -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_pt.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:|^RIP=" | head -20
