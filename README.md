# FPGA Audio Frequency Shifter

[![RTL tests](https://github.com/tien2805/FPGA-Audio-Frequency-Shifter/actions/workflows/ci.yml/badge.svg)](https://github.com/tien2805/FPGA-Audio-Frequency-Shifter/actions/workflows/ci.yml)

A stereo audio frequency shifter (ring modulator) in Verilog. It takes 24-bit I2S audio, multiplies it by a cosine carrier, and sends the result back out over I2S. The multiplication is done by a 24-stage CORDIC pipeline, so the RTL contains no multipliers.

**Status:** verified in simulation. It has not been tested on a board, and no Vivado timing or utilization report is available yet.

![ModelSim waveform: input audio in blue, frequency-shifted output in red](docs/images/modelsim_waveform.png)

## Results

All figures come from simulation and can be reproduced with the commands below.

| What | Result |
|---|---|
| CORDIC RTL against the fixed-point Python model | 24,800 of 24,800 vectors match bit for bit |
| Signal to noise and distortion (1 kHz tone, 500 Hz carrier) | 93.17 dB |
| RMS error against ideal math | 0.0156 % of full scale, after removing a fixed 0.03 % gain offset |
| Pipeline latency | 26 clock cycles (520 ns at 50 MHz) |

With a 500 Hz + 1200 Hz input and a 1 kHz carrier, the output has the expected sidebands at 200, 500, 1500 and 2200 Hz:

![Input and output waveforms with their spectrum](docs/images/demo_spectrum.png)

## Architecture

```text
I2S in -> i2s_rx -> async_fifo -> dc_remover -> cordic_core -> async_fifo -> i2s_tx -> I2S out
                                                     ^
                                             phase_accumulator

|---- bclk 3.072 MHz ----|------- sys_clk 50 MHz -------|---- bclk 3.072 MHz ----|
```

| Module | Role |
|---|---|
| `i2s_rx`, `i2s_tx` | 24-bit I2S receiver and transmitter |
| `async_fifo` | Clock domain crossing with Gray-coded pointers and two-stage synchronizers |
| `dc_remover` | First-order high-pass filter that removes DC offset |
| `phase_accumulator` | Generates the carrier phase from a 24-bit tuning word |
| `cordic_core` | 24-stage CORDIC with 32-bit internal registers and output saturation |
| `pitch_shift_ctrl` | Connects the DSP blocks, corrects the CORDIC gain with shifts and adds, and runs one core per channel |
| `pitch_shifter_top` | Top level |

## Run the tests

You need [Icarus Verilog](https://steveicarus.github.io/iverilog/), Python 3 and NumPy.

```bash
git clone https://github.com/tien2805/FPGA-Audio-Frequency-Shifter.git
cd FPGA-Audio-Frequency-Shifter/sim
pip install numpy

# Full-scale and quadrant corner cases
iverilog -g2012 -o corner_cases.vvp tb_corner_cases.v ../rtl/*.v
vvp -n corner_cases.vvp

# CORDIC RTL against the Python model
python check_cordic_vectors.py generate
iverilog -g2012 -o cordic_vectors.vvp tb_cordic_vectors.v ../rtl/cordic_core.v
vvp -n cordic_vectors.vvp
python check_cordic_vectors.py check

# Error against ideal math
python verify_metrics.py
```

To see the waveforms, use ModelSim. Run `python plot_demo.py generate` in `sim/`, then `do demo_run.do` in the ModelSim console. `python plot_demo.py plot` draws the spectrum above and also needs Matplotlib.

## Limitations

- The output contains both sidebands (input plus carrier and input minus carrier). This is ring modulation, not musical pitch shifting. A single-sideband version would need a Hilbert filter.
- Timing at 50 MHz is a design target. `syn/build.tcl` and `syn/sta_timing_analysis.tcl` are there to measure it in Vivado, but have no recorded results.
- The [project report](docs/Final_Report.pdf) describes an earlier 16-stage version, and its resource table is an estimate. The [LaTeX source](docs/main.tex) covers the 24-stage version.

## Team

Final project for a digital system design course at FPT University, by a team of five. The authors are listed in the [report](docs/Final_Report.pdf). I wrote the Verilog RTL modules.

## License

[MIT](LICENSE)
