# Build the independent Lab 6 USB target inside project_1.xpr.
# Usage: vivado -mode batch -source build_usb.tcl

set script_dir [file normalize [file dirname [info script]]]
set project_dir [file normalize [file join $script_dir ..]]
open_project [file join $project_dir project_1.xpr]

set_property AUTO_INCREMENTAL_CHECKPOINT 0 [get_runs usb_synth_1]
reset_run usb_synth_1
launch_runs usb_synth_1 -jobs 4
wait_on_run usb_synth_1

if {[get_property STATUS [get_runs usb_synth_1]] ne "synth_design Complete!"} {
    error "USB synthesis failed: [get_property STATUS [get_runs usb_synth_1]]"
}

launch_runs usb_impl_1 -to_step write_bitstream -jobs 4
wait_on_run usb_impl_1

if {[get_property STATUS [get_runs usb_impl_1]] ne "write_bitstream Complete!"} {
    error "USB implementation failed: [get_property STATUS [get_runs usb_impl_1]]"
}

puts "USB bitstream: [file join $project_dir project_1.runs usb_impl_1 usb_input_top.bit]"
close_project
exit
