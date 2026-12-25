#!/usr/bin/env python3
"""
build_iso.py — assemble the kerneLiOS ISO using ONLY our own NASM bootloader
as the El Torito boot image. No isolinux, no GRUB, no syslinux.

Steps:
  1. Assemble boot.asm -> boot.bin (with placeholder LBA constants).
  2. Build an ISO9660 + Joliet image with pycdlib, embedding boot.bin as
     the El Torito No-Emulation boot image, plus /boot/vmlinuz and
     /boot/initrd.img.
  3. Read back the LBA of vmlinuz and initrd from the ISO.
  4. Patch those LBA values into boot.asm (KERNEL_LBA / INITRD_LBA) and
     re-assemble boot.bin.
  5. Re-build the ISO with the patched boot image.
"""

import os, re, shutil, subprocess, sys
import pycdlib

SCRIPTS = "/home/z/my-project/scripts"
DL      = "/home/z/my-project/download"
NASM    = os.path.join(SCRIPTS, "nasm")
ASM     = os.path.join(SCRIPTS, "boot.asm")
BIN     = os.path.join(SCRIPTS, "boot.bin")

VMLINUZ = os.path.join(DL, "kernelios-vmlinuz-lts")
INITRD  = os.path.join(DL, "kernelios-initramfs-small.cpio.gz")
SQUASHFS = os.path.join(DL, "kernelios-rootfs.squashfs")
ISO_OUT = os.path.join(DL, "kernelios.iso")

VOL_ID = "KERNEIOS"


def run(cmd, **kw):
    print("+", " ".join(cmd) if isinstance(cmd, list) else cmd)
    r = subprocess.run(cmd, **kw)
    if r.returncode != 0:
        raise SystemExit(f"command failed: {cmd}")
    return r


def asm_once():
    run([NASM, "-f", "bin", ASM, "-o", BIN])


def patch_asm(kernel_lba, initrd_lba):
    with open(ASM, "r") as f:
        s = f.read()
    s = re.sub(r"^KERNEL_LBA\s+equ\s+\d+",
               f"KERNEL_LBA      equ {kernel_lba}", s, flags=re.M)
    s = re.sub(r"^INITRD_LBA\s+equ\s+\d+",
               f"INITRD_LBA      equ {initrd_lba}", s, flags=re.M)
    with open(ASM, "w") as f:
        f.write(s)


def build_iso():
    """Create the ISO. Returns (kernel_lba, initrd_lba)."""
    iso = pycdlib.PyCdlib()
    iso.new(interchange_level=4, joliet=3, rock_ridge="1.09",
            vol_ident=VOL_ID)

    # /boot directory
    iso.add_directory("/BOOT", rr_name="boot", joliet_path="/boot")

    # 1) boot image (our bootloader)
    iso.add_file(BIN, "/BOOT/BOOT.BIN;1", rr_name="boot.bin",
                 joliet_path="/boot/boot.bin")

    # 2) kernel
    iso.add_file(VMLINUZ, "/BOOT/VMLINUZ;1", rr_name="vmlinuz",
                 joliet_path="/boot/vmlinuz")

    # 3) initramfs (small stage-1 init)
    iso.add_file(INITRD, "/BOOT/INITRD.CP;1", rr_name="initrd.img",
                 joliet_path="/boot/initrd.img")

    # 4) squashfs root filesystem (mounted by stage-1 init)
    iso.add_file(SQUASHFS, "/BOOT/ROOTFS.SQ;1", rr_name="rootfs.squashfs",
                 joliet_path="/boot/rootfs.squashfs")

    # El Torito No-Emulation boot entry, pointing at our boot.bin
    iso.add_eltorito("/BOOT/BOOT.BIN;1",
                     bootcatfile="/BOOT.CAT;1",
                     media_name="noemul",     # No Emulation
                     boot_load_seg=0x07C0,
                     boot_load_size=1,
                     boot_info_table=False,
                     bootable=True)

    iso.write(ISO_OUT)
    iso.close()


def get_file_lba(iso_path, iso_filepath):
    """Open an ISO with pycdlib and return the 2048-byte LBA of a file."""
    iso = pycdlib.PyCdlib()
    iso.open(iso_path)
    rec = iso.get_record(iso_path=iso_filepath)
    lba = rec.extent_location()
    iso.close()
    return lba


def main():
    print("== Step 1: assemble boot.asm with placeholder LBA ==")
    patch_asm(100, 5200)         # placeholders
    asm_once()
    print(f"   boot.bin = {os.path.getsize(BIN)} bytes")

    print("== Step 2: build initial ISO ==")
    build_iso()
    print(f"   {ISO_OUT} = {os.path.getsize(ISO_OUT)} bytes")

    print("== Step 3: read LBAs of vmlinuz and initrd ==")
    k_lba = get_file_lba(ISO_OUT, "/BOOT/VMLINUZ;1")
    i_lba = get_file_lba(ISO_OUT, "/BOOT/INITRD.CP;1")
    print(f"   KERNEL_LBA = {k_lba}")
    print(f"   INITRD_LBA = {i_lba}")

    print("== Step 4: patch boot.asm with real LBA, re-assemble ==")
    patch_asm(k_lba, i_lba)
    asm_once()
    print(f"   boot.bin = {os.path.getsize(BIN)} bytes (patched)")

    print("== Step 5: rebuild ISO with patched boot.bin ==")
    build_iso()
    print(f"   {ISO_OUT} = {os.path.getsize(ISO_OUT)} bytes")

    # sanity check: LBAs should be unchanged (boot.bin size is constant)
    k2 = get_file_lba(ISO_OUT, "/BOOT/VMLINUZ;1")
    i2 = get_file_lba(ISO_OUT, "/BOOT/INITRD.CP;1")
    assert k2 == k_lba, f"vmlinuz LBA moved: {k_lba} -> {k2}"
    assert i2 == i_lba, f"initrd LBA moved: {i_lba} -> {i2}"
    print(f"   OK: vmlinuz@{k2}, initrd@{i2}")

    print("\nDONE:", ISO_OUT)


if __name__ == "__main__":
    main()
