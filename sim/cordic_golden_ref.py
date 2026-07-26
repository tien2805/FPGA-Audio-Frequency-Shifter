import numpy as np
import os

def float_to_q(val, frac_bits=23):
    """Convert float to Q1.23 fixed-point integer"""
    max_val = (1 << 23) - 1
    min_val = -(1 << 23)
    q_val = int(round(val * (1 << frac_bits)))
    if q_val > max_val: q_val = max_val
    if q_val < min_val: q_val = min_val
    # Output as 24-bit unsigned integer equivalent for hex formatting
    return q_val & 0xFFFFFF

def cordic_sw(angle, n_iter=24):
    """Software floating-point CORDIC model (24 iterations)"""
    K = 0.6072529350088814  # CORDIC gain constant for 24 stages
    x, y, z = K, 0.0, angle
    if z > (np.pi / 2):
        x, y, z = -x, -y, z - np.pi
    elif z < -(np.pi / 2):
        x, y, z = -x, -y, z + np.pi
    for i in range(n_iter):
        d = 1.0 if z >= 0 else -1.0
        x_new = x - d * y * (2**(-i))
        y_new = y + d * x * (2**(-i))
        z_new = z - d * np.arctan(2**(-i))
        x, y, z = x_new, y_new, z_new
    return x, y  # cos, sin

def cordic_fixed_exact(x_in_q24, y_in_q24, phase_in_q24, n_iter=24):
    """
    Bit-exact Golden Model matching Verilog RTL CORDIC architecture:
    - 24 iterations (0 to 23)
    - 32-bit internal accumulators (8 guard bits: 1 MSB dynamic range protection, 7 LSB fractional precision)
    - Output saturation clamping against integer overflow
    """
    # ArcTangent lookup table in Q1.31 integer format (24-bit + 8 guard bits)
    atan_table = [int(round((np.arctan(2**(-i)) / np.pi) * (1 << 31))) for i in range(24)]
    
    # Helper to sign-extend 24-bit integer to Python int
    def sign_ext24(val):
        val = val & 0xFFFFFF
        return (val ^ 0x800000) - 0x800000

    x = sign_ext24(x_in_q24) << 7  # Expand amplitude to 32-bit (1 MSB headroom + 7 LSB guard zeroes)
    y = sign_ext24(y_in_q24) << 7
    z = sign_ext24(phase_in_q24) << 8  # Expand angle to 32-bit Q1.31 (8 guard bits)

    POS_HALF_PI = 0x400000 << 8
    NEG_HALF_PI = -(0x400000 << 8)
    HALF_TURN   = 0x800000 << 8

    # Quadrant pre-mapping
    if z > POS_HALF_PI or z < NEG_HALF_PI:
        x = -x
        y = -y
        z = (z + HALF_TURN) if z < 0 else (z - HALF_TURN)

    # 24 pipeline stages
    for i in range(n_iter):
        d = 1 if z >= 0 else -1
        x_shift = x >> i
        y_shift = y >> i
        if d == 1:
            x_new = x - y_shift
            y_new = y + x_shift
            z_new = z - atan_table[i]
        else:
            x_new = x + y_shift
            y_new = y - x_shift
            z_new = z + atan_table[i]
        x, y, z = x_new, y_new, z_new

    # Strip 7 LSB guard bits and perform saturation clamping
    x_out = x >> 7
    y_out = y >> 7

    if x_out > 8388607: x_out = 8388607
    elif x_out < -8388608: x_out = -8388608

    if y_out > 8388607: y_out = 8388607
    elif y_out < -8388608: y_out = -8388608

    return (x_out & 0xFFFFFF), (y_out & 0xFFFFFF)
def generate_vectors():
    # Test angles from -pi to pi (excluding exact pi to avoid overflow in Q format)
    angles = np.linspace(-np.pi + 0.001, np.pi - 0.001, 1000)
    
    with open("cordic_vectors.txt", "w") as f:
        for a in angles:
            cos_ref, sin_ref = cordic_sw(a)
            # Map angle from [-pi, pi] to [-1.0, 1.0) for the FPGA
            angle_q = float_to_q(a / np.pi)  
            cos_q   = float_to_q(cos_ref)
            sin_q   = float_to_q(sin_ref)
            # Write out as Hex strings
            f.write(f"{angle_q:06X} {cos_q:06X} {sin_q:06X}\n")

if __name__ == "__main__":
    generate_vectors()
    print("Generated cordic_vectors.txt successfully.")
