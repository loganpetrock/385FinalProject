# Standalone synthesis check for the controller-facing DDR3 ROM subsystem.
# This intentionally does not require a generated MIG IP: the native UI is
# represented by top-level ports and constrained at its expected clock rates.

set script_dir [file dirname [file normalize [info script]]]
set project_dir [file normalize [file join $script_dir ..]]
set source_dir [file join $project_dir project_1.srcs sources_1 new]
set report_dir [file join $script_dir reports]
file mkdir $report_dir

read_verilog -sv [list \
    [file join $source_dir gb_cartridge_rom_bridge.sv] \
    [file join $source_dir gb_async_req_rsp_bridge.sv] \
    [file join $source_dir gb_mig_rom_reader.sv] \
    [file join $source_dir gb_ddr3_rom_subsystem.sv]]

synth_design -mode out_of_context \
    -top gb_ddr3_rom_subsystem \
    -part xc7s50csga324-2

create_clock -name cpu_clk -period 10.000 [get_ports cpu_clk_i]
# The handout's nominal 2:1 UI clock is 166.7 MHz. The board runs slightly
# slower, so 6 ns is a conservative standalone timing target.
create_clock -name ui_clk -period 6.000 [get_ports ui_clk_i]
set_clock_groups -asynchronous \
    -group [get_clocks cpu_clk] \
    -group [get_clocks ui_clk]

report_utilization -file [file join $report_dir ddr3_subsystem_utilization.rpt]
report_timing_summary -delay_type min_max -max_paths 10 \
    -file [file join $report_dir ddr3_subsystem_timing.rpt]
report_cdc -details \
    -file [file join $report_dir ddr3_subsystem_cdc.rpt]

set timing_paths [get_timing_paths -max_paths 1 -nworst 1]
if {[llength $timing_paths] > 0} {
    set worst_slack [get_property SLACK [lindex $timing_paths 0]]
    puts "DDR3_SUBSYSTEM_WORST_SLACK=$worst_slack"
}
puts "DDR3_SUBSYSTEM_SYNTHESIS_PASS"
