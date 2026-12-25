#!/usr/bin/env python3
"""Test wm.bin in QEMU via stdio monitor - extended version."""
import os, socket, subprocess, time, sys, pty

QEMU_BIN = "/home/z/my-project/tools/qemu-modules/qemu-system-i386"
QEMU_BIOS = "/home/z/my-project/tools/qemu-bios"
HDD_IMG = "/home/z/my-project/download/os/build/myos-hdd.img"
SCREEN_PPM = "/tmp/wm_screen.ppm"
SCREEN_PNG = "/tmp/wm_screen.png"
SERIAL_LOG = "/tmp/qemu_wm.log"

def main():
    env = os.environ.copy()
    env["LD_LIBRARY_PATH"] = "/home/z/my-project/tools/libs"
    env["QEMU_MODULE_DIR"] = "/home/z/my-project/tools/qemu-modules"

    for f in [SCREEN_PPM, SCREEN_PNG, SERIAL_LOG]:
        if os.path.exists(f):
            try: os.unlink(f)
            except: pass

    master, slave = pty.openpty()
    qemu_proc = subprocess.Popen([
        QEMU_BIN,
        "-L", QEMU_BIOS,
        "-drive", f"file={HDD_IMG},format=raw,if=ide",
        "-boot", "c",
        "-m", "32",
        "-display", "none",
        "-monitor", "stdio",
        "-serial", f"file:{SERIAL_LOG}",
    ], stdin=slave, stdout=slave, stderr=slave, env=env)
    os.close(slave)

    time.sleep(0.5)
    try:
        os.set_blocking(master, False)
        data = os.read(master, 4096)
        print("MONITOR GREETING:", data.decode(errors="replace")[:200])
    except BlockingIOError:
        print("(no greeting yet)")

    def send(cmd, wait=0.15):
        os.write(master, (cmd + "\n").encode())
        time.sleep(wait)
        try:
            return os.read(master, 8192).decode(errors="replace")
        except BlockingIOError:
            return ""

    # Wait for full OS boot
    print("Waiting for OS boot (12s)...")
    time.sleep(12)

    # Take a screenshot first to see the state
    send(f"screendump /tmp/wm_screen_1_boot.ppm")
    time.sleep(1)

    # Type "run wm.bin"
    print("Sending: run wm.bin")
    keys = ["r","u","n","space","w","m","dot","b","i","n","ret"]
    for k in keys:
        send(f"sendkey {k}", wait=0.12)

    # Wait for wm to start rendering
    print("Waiting 6s for wm render...")
    time.sleep(6)
    send(f"screendump {SCREEN_PPM}")
    time.sleep(1)

    # Move the mouse (use mouse_move command which sends relative motion)
    print("Moving mouse...")
    send("mouse_move 50 50", wait=0.3)
    time.sleep(0.5)
    send("mouse_move 100 100", wait=0.3)
    time.sleep(0.5)
    send("mouse_move 150 80", wait=0.3)
    time.sleep(1)
    send(f"screendump /tmp/wm_screen_2_moved.ppm")
    time.sleep(1)

    # Quit
    send("quit")
    time.sleep(0.5)

    try:
        qemu_proc.wait(timeout=3)
    except subprocess.TimeoutExpired:
        qemu_proc.kill()
    os.close(master)

    # Print serial log
    print("\n=== SERIAL LOG ===")
    if os.path.exists(SERIAL_LOG):
        with open(SERIAL_LOG, "r", errors="replace") as f:
            content = f.read()
            print(f"(total {len(content)} bytes)")
            print(content[-4000:])
    else:
        print("(no serial log)")

    # Convert all PPMs to PNG
    for name in ["/tmp/wm_screen_1_boot", "/tmp/wm_screen_2_moved", "/tmp/wm_screen"]:
        for ext in [".ppm"]:
            ppm = name + ext
            png = name + ".png"
            if os.path.exists(ppm):
                try:
                    from PIL import Image
                    img = Image.open(ppm)
                    img.save(png)
                    print(f"Converted {ppm} ({os.path.getsize(ppm)}b) -> {png} ({os.path.getsize(png)}b)")
                except Exception as e:
                    print(f"Convert failed for {ppm}: {e}")

if __name__ == "__main__":
    main()
