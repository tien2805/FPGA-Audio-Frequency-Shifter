"""Compare the CORDIC RTL with the fixed-point Python model, bit for bit.

Usage (from sim/):
    python check_cordic_vectors.py generate   # writes cordic_in.hex
    iverilog -g2012 -o cordic_vectors.vvp tb_cordic_vectors.v ../rtl/cordic_core.v
    vvp -n cordic_vectors.vvp                 # writes cordic_out.hex
    python check_cordic_vectors.py check      # exits 1 on any mismatch
"""
import random
import sys

import numpy as np

from cordic_golden_ref import cordic_fixed_exact, float_to_q
from verify_metrics import compute_snr_thd

SAMPLE_RATE = 48000
TONE_SAMPLES = 4800      # 1 kHz tone at 90% full scale, 500 Hz carrier
RANDOM_SAMPLES = 20000   # random amplitude and phase


def signed24(value):
    return (value ^ 0x800000) - 0x800000


def generate():
    rng = random.Random(1)
    vectors = []
    phase = 0
    phase_step = float_to_q(2 * 500 / SAMPLE_RATE)
    for i in range(TONE_SAMPLES):
        x = signed24(float_to_q(0.9 * np.sin(2 * np.pi * 1000 * i / SAMPLE_RATE)))
        # Same shift-and-add gain correction as rtl/pitch_shift_ctrl.v
        scaled = (x >> 1) + (x >> 3) - (x >> 6) - (x >> 9)
        vectors.append((scaled & 0xFFFFFF, phase))
        phase = (phase + phase_step) & 0xFFFFFF
    for _ in range(RANDOM_SAMPLES):
        vectors.append((rng.randrange(-5000000, 5000000) & 0xFFFFFF, rng.randrange(1 << 24)))
    with open("cordic_in.hex", "w") as f:
        f.writelines(f"{x:06X}{p:06X}\n" for x, p in vectors)
    print(f"Wrote {len(vectors)} vectors to cordic_in.hex")


def check():
    with open("cordic_in.hex") as f:
        inputs = f.read().split()
    with open("cordic_out.hex") as f:
        outputs = f.read().split()
    expected_count = TONE_SAMPLES + RANDOM_SAMPLES
    if len(inputs) != expected_count or len(outputs) != expected_count:
        sys.exit(f"FAIL: expected {expected_count} vectors, got {len(inputs)} in and {len(outputs)} out")

    mismatches = 0
    tone = []
    for i, (vec, out) in enumerate(zip(inputs, outputs)):
        rtl = (int(out[:6], 16), int(out[6:], 16))
        if rtl != cordic_fixed_exact(int(vec[:6], 16), 0, int(vec[6:], 16)):
            mismatches += 1
        if i < TONE_SAMPLES:
            tone.append(signed24(rtl[0]) / (1 << 23))

    sndr, _ = compute_snr_thd(np.array(tone), SAMPLE_RATE)
    print(f"Vectors: {expected_count}, mismatches: {mismatches}, tone SNDR: {sndr:.2f} dB")
    if mismatches:
        sys.exit("FAIL: RTL and Python model differ")
    print("PASS: RTL matches the Python model bit for bit")


if __name__ == "__main__":
    if sys.argv[1:] == ["generate"]:
        generate()
    elif sys.argv[1:] == ["check"]:
        check()
    else:
        sys.exit(__doc__)
