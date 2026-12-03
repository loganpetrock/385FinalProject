set script_dir [file normalize [file dirname [info script]]]
set project_dir [file normalize [file join $script_dir ..]]
set bitstream [file join $project_dir project_1.runs combined_ddr3_impl_1 \
                   gb_usb_ddr3_top_with_usb.bit]
if {![file exists $bitstream]} { error "Bitstream does not exist: $bitstream" }

open_hw_manager
connect_hw_server -allow_non_jtag
set targets [get_hw_targets -quiet]
puts "AVAILABLE_HW_TARGETS=$targets"
if {[llength $targets] == 0} {
    error "No JTAG hardware target is currently enumerated"
}
current_hw_target [lindex $targets 0]
open_hw_target [current_hw_target]
set device [lindex [get_hw_devices -quiet xc7s50*] 0]
if {$device eq ""} { error "No xc7s50 device was found on JTAG" }
current_hw_device $device
refresh_hw_device -update_hw_probes false $device
set_property PROGRAM.FILE $bitstream $device
program_hw_devices $device
refresh_hw_device -update_hw_probes false $device
puts "COMBINED_DDR3_PROGRAM_PASS=$bitstream"
close_hw_manager
exit
