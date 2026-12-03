set script_dir [file dirname [file normalize [info script]]]
set project_dir [file normalize [file join $script_dir .. ..]]
set output_dir [file join $script_dir output]
set report_dir [file join $script_dir reports]
file mkdir $output_dir
file mkdir $report_dir

set mig_xci [file join $project_dir project_1.srcs sources_1 ip \
                 mig_7series_0 mig_7series_0.xci]
set ref_xci [file join $project_dir project_1.srcs sources_1 ip \
                 ddr_ref_clk_wiz ddr_ref_clk_wiz.xci]

create_project -in_memory -part xc7s50csga324-2
set_property target_language Verilog [current_project]
read_ip [list $mig_xci $ref_xci]
set_property generate_synth_checkpoint false [get_files $mig_xci]
set_property generate_synth_checkpoint false [get_files $ref_xci]
generate_target all [get_ips mig_7series_0 ddr_ref_clk_wiz]
source [file join $script_dir .. apply_urbana_mig_workaround.tcl]
apply_urbana_mig_workaround [file join $project_dir project_1.srcs sources_1 ip \
                                 mig_7series_0 mig_7series_0 user_design rtl \
                                 mig_7series_0_mig.v]
update_compile_order -fileset sources_1
read_verilog -sv [file join $script_dir gb_ddr3_memory_test_top.sv]
read_xdc [file join $script_dir gb_ddr3_memory_test_top.xdc]

synth_design -top gb_ddr3_memory_test_top -part xc7s50csga324-2
opt_design
place_design
phys_opt_design
route_design

report_drc -file [file join $report_dir memory_test_drc.rpt]
report_utilization -file [file join $report_dir memory_test_utilization.rpt]
report_timing_summary -delay_type min_max -max_paths 20 \
    -file [file join $report_dir memory_test_timing.rpt]
write_bitstream -force [file join $output_dir gb_ddr3_memory_test_top.bit]

set paths [get_timing_paths -max_paths 1 -nworst 1]
if {[llength $paths] > 0} {
    puts "MEMORY_TEST_WORST_SLACK=[get_property SLACK [lindex $paths 0]]"
}
puts "URBANA_DDR3_MEMORY_TEST_BITSTREAM_PASS"
