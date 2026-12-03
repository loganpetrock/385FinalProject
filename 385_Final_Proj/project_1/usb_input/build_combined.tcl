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

# Managed IP can only belong to one Vivado source set. The Game Boy memories,
# video clock, and HDMI transmitter are owned by their original source sets,
# so temporarily link their generated OOC checkpoints into this combined run.
# The links are removed again before the project is closed so project_1.xpr
# remains portable and never depends on ignored project_1.gen files.
set shared_ip_pairs [list \
    OAM.xci OAM.dcp \
    Test_ROM.xci Test_ROM.dcp \
    VRAM.xci VRAM.dcp \
    WRAM.xci WRAM.dcp \
    clk_wiz_0.xci clk_wiz_0.dcp \
    hdmi_tx_0.xci hdmi_tx_0.dcp]
set transient_ip_dcps [list]
foreach {xci_pattern dcp_pattern} $shared_ip_pairs {
    set xci_file [lindex [get_files -all -quiet *$xci_pattern] 0]
    if {$xci_file eq ""} {
        error "Could not find shared IP source: $xci_pattern"
    }

    # A COE content change does not always make Vivado mark an existing block
    # memory checkpoint stale. Force Test_ROM regeneration so synthesis embeds
    # the exact interactive program checked into the source tree.
    if {$xci_pattern eq "Test_ROM.xci"} {
        reset_target all $xci_file
    }
    generate_target all $xci_file

    # generate_target recreates the IP HDL but does not recreate the OOC DCP
    # removed by reset_target. Synthesize Test_ROM now so the combined source
    # set receives a checkpoint containing the new COE contents.
    if {$xci_pattern eq "Test_ROM.xci"} {
        set test_rom_ip [get_ips -quiet Test_ROM]
        if {$test_rom_ip eq ""} {
            error "Could not find Test_ROM IP object after regeneration"
        }
        synth_ip $test_rom_ip
    }

    set dcp_file [lindex [get_files -all -quiet *$dcp_pattern] 0]
    if {$dcp_file eq ""} {
        error "Could not find generated IP checkpoint: $dcp_pattern"
    }
    if {[get_files -quiet -of_objects [get_filesets combined_sources] $dcp_file] eq ""} {
        add_files -norecurse -fileset combined_sources $dcp_file
    }
    lappend transient_ip_dcps $dcp_file
}

# OOC checkpoints intentionally omit their normal in-context constraints.
# Restore the video clock wizard constraints for implementation and timing.
set transient_clock_xdcs [list]
foreach xdc_pattern [list clk_wiz_0_board.xdc clk_wiz_0.xdc] {
    set xdc_file [lindex [get_files -all -quiet *$xdc_pattern] 0]
    if {$xdc_file eq ""} {
        error "Could not find generated clock constraint: $xdc_pattern"
    }
    if {[get_files -quiet -of_objects [get_filesets combined_constrs] $xdc_file] eq ""} {
        add_files -norecurse -fileset combined_constrs $xdc_file
    }
    lappend transient_clock_xdcs $xdc_file
}
update_compile_order -fileset combined_sources

reset_run combined_synth_1
launch_runs combined_impl_1 -to_step write_bitstream -jobs 4
wait_on_run combined_impl_1

set combined_status [get_property STATUS [get_runs combined_impl_1]]
if {$combined_status ne "write_bitstream Complete!"} {
    error "Combined implementation failed: $combined_status"
}

open_run combined_impl_1
set worst_path [lindex [get_timing_paths -max_paths 1 -nworst 1] 0]
if {$worst_path eq ""} {
    error "Combined implementation produced no timing paths"
}
set combined_wns [get_property SLACK $worst_path]
puts "Combined WNS (ns): $combined_wns"
if {$combined_wns < 0.0} {
    error "Combined implementation failed timing with WNS $combined_wns ns"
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

# Do not persist references to generated, Git-ignored products in the XPR.
# close_design first because Vivado will otherwise retain files referenced by
# the currently open implemented design even after remove_files is called.
close_design
foreach generated_file $transient_ip_dcps {
    set combined_copy [get_files -quiet -of_objects [get_filesets combined_sources] $generated_file]
    if {$combined_copy ne ""} {
        remove_files -fileset combined_sources $combined_copy
    }
}
foreach generated_file $transient_clock_xdcs {
    set combined_copy [get_files -quiet -of_objects [get_filesets combined_constrs] $generated_file]
    if {$combined_copy ne ""} {
        remove_files -fileset combined_constrs $combined_copy
    }
}

close_project
exit
