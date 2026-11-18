# Build the one-bitstream HDMI + Lab 6 USB hardware target.
# Usage:
#   vivado -mode batch -source build_combined.tcl
#   vivado -mode batch -source build_combined.tcl -tclargs path/to/mb_usb.elf

set script_dir [file normalize [file dirname [info script]]]
set project_dir [file normalize [file join $script_dir ..]]
open_project [file join $project_dir project_1.xpr]

# Keep memory-map generation enabled for this target so the MicroBlaze program
# can later be embedded in the bitstream with updatemem.
set_property MEM.ENABLE_MEMORY_MAP_GENERATION 1 [current_project]
set_property AUTO_INCREMENTAL_CHECKPOINT 0 [get_runs combined_synth_1]

reset_run combined_synth_1
launch_runs combined_impl_1 -to_step write_bitstream -jobs 4
wait_on_run combined_impl_1

set combined_status [get_property STATUS [get_runs combined_impl_1]]
if {$combined_status ne "write_bitstream Complete!"} {
    error "Combined implementation failed: $combined_status"
}

set run_dir [file join $project_dir project_1.runs combined_impl_1]
set base_bit [file join $run_dir gb_usb_top.bit]
puts "Combined hardware bitstream: $base_bit"

if {$argc > 0} {
    set usb_elf [file normalize [lindex $argv 0]]
    if {![file exists $usb_elf]} {
        error "USB ELF does not exist: $usb_elf"
    }

    set mem_info [file join $run_dir gb_usb_top.mmi]
    set programmed_bit [file join $run_dir gb_usb_top_with_usb.bit]
    update_mem \
        -force \
        -meminfo $mem_info \
        -data $usb_elf \
        -proc usb_system/microblaze_usb/microblaze_0 \
        -bit $base_bit \
        -out $programmed_bit
    puts "Combined HDMI + running USB bitstream: $programmed_bit"
} else {
    puts "No ELF supplied; the base bitstream contains the MicroBlaze bootloop only."
}

close_project
exit
