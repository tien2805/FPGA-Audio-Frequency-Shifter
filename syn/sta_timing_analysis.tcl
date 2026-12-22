# ==============================================================================
# Script: sta_timing_analysis.tcl
# Purpose: Xilinx Vivado Static Timing Analysis (STA) & Synthesis Automation
# Addressing Critique #7: Formal Verification of Clock Closure @ 50 MHz
# ==============================================================================

# 1. Create Project & Load RTL Architecture
create_project -force pitch_shifter_sta ./vivado_sta -part xc7z020clg400-1
add_files ../rtl/cordic_core.v
add_files ../rtl/phase_accumulator.v
add_files ../rtl/dc_remover.v
add_files ../rtl/pitch_shift_ctrl.v
add_files ../rtl/async_fifo.v
add_files ../rtl/i2s_rx.v
add_files ../rtl/i2s_tx.v
add_files ../rtl/pitch_shifter_top.v
set_property top pitch_shifter_top [current_fileset]

# 2. Define Timing Constraints (SDC / XDC equivalent in TCL)
# System Clock: 50.000 MHz (Period: 20.000 ns)
create_clock -period 20.000 -name sys_clk -waveform {0.000 10.000} [get_ports sys_clk]
# Audio Bit Clock: 3.072 MHz (Period: 325.520 ns)
create_clock -period 325.520 -name bclk -waveform {0.000 162.760} [get_ports bclk]

# Asynchronous Clock Domain Crossing (CDC) False Path between SYS and BCLK domains
set_clock_groups -asynchronous -group [get_clocks sys_clk] -group [get_clocks bclk]

# 3. Run Logic Synthesis
synth_design -top pitch_shifter_top -part xc7z020clg400-1 -directive Retimed

# 4. Generate Formal STA Timing Reports (Addressing Critique #7)
report_timing_summary -file ./sta_summary_report.txt -max_paths 10 -nworst 1
report_clock_utilization -file ./clock_utilization_report.txt

# Print the slack values Vivado measured in this run
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]

puts "Worst setup slack (WNS): $wns ns at 20.000 ns (50 MHz)"
puts "Worst hold slack (WHS): $whs ns"
if {$wns < 0 || $whs < 0} {
    puts "Timing NOT met. See sta_summary_report.txt"
} else {
    puts "Timing met after synthesis. See sta_summary_report.txt"
}
close_project
