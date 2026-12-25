#!/usr/bin/env python3
"""check_wav.py — проверяет /tmp/qemu-audio2.wav: есть ли реальный звук (не тишина)."""
import sys, wave, struct, math

path = sys.argv[1] if len(sys.argv) > 1 else "/tmp/qemu-audio2.wav"
try:
    w = wave.open(path, "rb")
except Exception as e:
    print(f"WAV-READ-FAIL: {e}")
    sys.exit(1)

nch, sw, fr, nf = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
dur = nf / fr if fr else 0
peak = 0.0
sq = 0.0
cnt = 0
while True:
    data = w.readframes(1 << 16)
    if not data:
        break
    fmt = {1: "b", 2: "h", 4: "i"}[sw]
    size = struct.calcsize(fmt)
    vals = struct.unpack(f"<{len(data)//size}{fmt}", data[: len(data) // size * size])
    for v in vals:
        peak = max(peak, abs(v))
        sq += v * v
        cnt += 1
rms = math.sqrt(sq / cnt) if cnt else 0.0
full = float(1 << (8 * sw - 1))
print(f"file={path} ch={nch} sr={fr} dur={dur:.1f}s peak={peak/full:.4f} rms={rms/full:.4f}")
if rms > 0.01:
    print("VERDICT: AUDIO-FLOWS (real audio reached HDA/QEMU)")
elif peak > 0:
    print("VERDICT: WEAK (signal present but very quiet)")
else:
    print("VERDICT: SILENCE (no audio reached HDA/QEMU)")
