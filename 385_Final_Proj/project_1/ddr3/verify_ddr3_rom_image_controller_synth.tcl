set script_dir [file dirname [file normalize [info script]]]
set project_dir [file normalize [file join $script_dir ..]]
set source_dir [file join $project_dir project_1.srcs sources_1 new]
set report_dir [file join $script_dir reports]
file mkdir $report_dir

create_project -in_memory -part xc7s50csga324-2
set_property target_language Verilog [current_project]
read_verilog -sv [list \
    [file join $source_dir gb_cartridge_rom_bridge.sv] \
    [file join $source_dir gb_async_req_rsp_bridge.sv] \
    [file join $source_dir gb_mig_rom_reader.sv] \
    [file join $source_dir gb_ddr3_rom_subsystem.sv] \
    [file join $source_dir gb_mig_rom_loader.sv] \
    [file join $source_dir gb_ddr3_rom_image_controller.sv]]

synth_design -top gb_ddr3_rom_image_controller -part xc7s50csga324-2
create_clock -name cpu_clk -period 10.000 [get_ports cpu_clk_i]
create_clock -name ui_clk -period 6.000 [get_ports ui_clk_i]
set_clock_groups -asynchronous \
    -group [get_clocks cpu_clk] \
    -group [get_clocks ui_clk]

report_utilization -file [file join $report_dir ddr3_rom_image_controller_utilization.rpt]
report_timing_summary -delay_type max -max_paths 20 \
    -file [file join $report_dir ddr3_rom_image_controller_timing.rpt]
set cdc_report [file join $report_dir ddr3_rom_image_controller_cdc.rpt]
report_cdc -details -file $cdc_report

set cdc_file [open $cdc_report r]
set cdc_text [read $cdc_file]
close $cdc_file
if {[regexp {Critical[[:space:]]+[1-9][0-9]*} $cdc_text]} {
    error "DDR3 image controller has a critical CDC finding"
}

set worst_setup_paths [get_timing_paths -delay_type max -max_paths 1 -nworst 1]
set worst_hold_paths [get_timing_paths -delay_type min -max_paths 1 -nworst 1]
if {[llength $worst_setup_paths] > 0} {
    set setup_slack [get_property SLACK [lindex $worst_setup_paths 0]]
    puts "DDR3_IMAGE_CONTROLLER_WNS=$setup_slack"
    if {$setup_slack < 0.0} {
        error "DDR3 image controller has a setup timing violation"
    }
}
if {[llength $worst_hold_paths] > 0} {
    set hold_slack [get_property SLACK [lindex $worst_hold_paths 0]]
    # Hold timing from an unplaced synthesis-only netlist is an estimate;
    # implementation is responsible for inserting routing delay as needed.
    puts "DDR3_IMAGE_CONTROLLER_PREPLACE_WHS=$hold_slack"
}
puts "DDR3_IMAGE_CONTROLLER_SYNTHESIS_PASS"
