#!/bin/bash
export QEMU_MODULE_DIR=/tmp/my-project/tools/qemu-modules
export LD_LIBRARY_PATH=/tmp/my-project/tools/libs
cd /tmp
(
  sleep 5
  # Dump boot_params at 0x10000 (linear) = 0x1000:0x0000
  # loadflags at 0x10210
  echo "xp /1bx 0x10210"
  sleep 1
  # code32_start at 0x10214
  echo "xp /4bx 0x10214"
  sleep 1
  # ramdisk_image at 0x10218
  echo "xp /4bx 0x10218"
  sleep 1
  # ramdisk_size at 0x1021c
  echo "xp /4bx 0x1021c"
  sleep 1
  # heap_end_ptr at 0x10224
  echo "xp /2bx 0x10224"
  sleep 1
  # cmd_line_ptr at 0x1022c
  echo "xp /4bx 0x1022c"
  sleep 1
  # ramdisk_max at 0x10230
  echo "xp /4bx 0x10230"
  sleep 1
  # xloadflags at 0x10236
  echo "xp /2bx 0x10236"
  sleep 1
  # init_size at 0x10260
  echo "xp /4bx 0x10260"
  sleep 1
  # pref_address at 0x10258
  echo "xp /4bx 0x10258"
  sleep 1
  echo "quit"
) | timeout 15 /tmp/my-project/tools/bin/qemu-system-x86_64 \
  -L /tmp/my-project/tools/qemu-bios \
  -kernel /home/z/my-project/download/kernelios-vmlinuz-lts \
  -initrd /home/z/my-project/download/kernelios-initramfs-small.cpio.gz \
  -append "console=ttyS0,115200 init=/init KERNEIOS=1" \
  -accel tcg -m 2048 \
  -vga virtio -display none \
  -no-reboot -no-shutdown \
  -serial file:/tmp/serial_kp.txt -monitor stdio 2>&1 | \
  grep -E "^[0-9a-f]{16}:" | head -20
