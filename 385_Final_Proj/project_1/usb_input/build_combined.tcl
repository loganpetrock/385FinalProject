# Build the one-bitstream HDMI + Lab 6 USB hardware target.
# Usage:
#   vivado -mode batch -source build_combined.tcl
#   vivado -mode batch -source build_combined.tcl -tclargs path/to/mb_usb.elf
#
# With no argument, the script embeds the verified firmware stored in
# usb_input/firmware/mb_usb.elf. An explicit ELF argument may be supplied to
# test a newly compiled firmware image.

set script_dir [file normalize [file dirname [info script]]]
set project_dir [file normalize [file join $script_dir ..]]
open_project [file join $project_dir project_1.xpr]

# Keep memory-map generation enabled for this target so the MicroBlaze program
# can later be embedded in the bitstream with updatemem.
set_property MEM.ENABLE_MEMORY_MAP_GENERATION 1 [current_project]
set_property AUTO_INCREMENTAL_CHECKPOINT 0 [get_runs combined_synth_1]

# Generated block-design products are intentionally excluded from Git. Create
# them at the portable project-local path before starting a fresh-machine build.
set usb_bd [get_files -quiet */usb_sources/bd/mb_block/mb_block.bd]
if {$usb_bd eq ""} {
    error "Could not find the mb_block MicroBlaze block design"
}
generate_target all $usb_bd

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
} else {
    set usb_elf [file normalize [file join $script_dir firmware mb_usb.elf]]
}

if {![file exists $usb_elf]} {
    error "USB ELF does not exist: $usb_elf"
}

set mem_info [file join $run_dir gb_usb_top.mmi]
set programmed_bit [file join $run_dir gb_usb_top_with_usb.bit]
set updatemem_cmd [auto_execok updatemem]
if {$updatemem_cmd eq ""} {
    error "Could not find the Vivado updatemem utility on PATH"
}

# Vivado 2022.2 does not expose update_mem as a Tcl command in every licensed
# installation, so invoke the standalone utility that ships beside Vivado.
if {[catch {
    exec {*}$updatemem_cmd \
        -force \
        -meminfo $mem_info \
        -data $usb_elf \
        -proc usb_system/microblaze_usb/microblaze_0 \
        -bit $base_bit \
        -out $programmed_bit
} updatemem_output]} {
    error "Failed to embed USB firmware:\n$updatemem_output"
}
puts $updatemem_output
puts "Embedded USB firmware: $usb_elf"
puts "Combined HDMI + running USB bitstream: $programmed_bit"

close_project
exit
