# Idempotently register the Lab 6 USB keyboard design in project_1.xpr.
# Run with Vivado 2022.2 from any directory:
#   vivado -mode batch -source integrate_usb_sources.tcl

set script_dir [file normalize [file dirname [info script]]]
set project_dir [file normalize [file join $script_dir ..]]
set project_file [file join $project_dir project_1.xpr]
set source_root [file join $project_dir project_1.srcs]

open_project $project_file
set_property MEM.ENABLE_MEMORY_MAP_GENERATION 0 [current_project]

if {[get_filesets -quiet usb_sources] eq ""} {
    create_fileset -srcset usb_sources
}
if {[get_filesets -quiet usb_constrs] eq ""} {
    create_fileset -constrset usb_constrs
}

set usb_sources [list \
    [file join $source_root usb_sources new usb_input_top.sv] \
    [file join $source_root usb_sources new hex_driver.sv] \
    [file join $source_root usb_sources bd mb_block mb_block.bd]]
foreach source_file $usb_sources {
    if {[get_files -quiet -of_objects [get_filesets usb_sources] $source_file] eq ""} {
        add_files -norecurse -fileset usb_sources $source_file
    }
}

set usb_xdc [file join $source_root usb_constrs new usb_input_top.xdc]
if {[get_files -quiet -of_objects [get_filesets usb_constrs] $usb_xdc] eq ""} {
    add_files -norecurse -fileset usb_constrs $usb_xdc
}

set_property top usb_input_top [get_filesets usb_sources]
set_property top_auto_set 0 [get_filesets usb_sources]
update_compile_order -fileset usb_sources

if {[get_runs -quiet usb_synth_1] eq ""} {
    create_run usb_synth_1 \
        -part xc7s50csga324-2 \
        -flow {Vivado Synthesis 2022} \
        -strategy {Vivado Synthesis Defaults} \
        -srcset usb_sources \
        -constrset usb_constrs
}
if {[get_runs -quiet usb_impl_1] eq ""} {
    create_run usb_impl_1 \
        -part xc7s50csga324-2 \
        -flow {Vivado Implementation 2022} \
        -strategy {Vivado Implementation Defaults} \
        -constrset usb_constrs \
        -parent_run usb_synth_1
}

# A portable project should not retain machine-local incremental checkpoints.
set_property AUTO_INCREMENTAL_CHECKPOINT 0 [get_runs usb_synth_1]

# The USB application is downloaded over JTAG rather than embedded in the
# bitstream. Excluding generated ELF/BMM files also keeps their MicroBlaze
# scope from leaking into the independent Game Boy implementation run.
set usb_bd [get_files -quiet */usb_sources/bd/mb_block/mb_block.bd]
generate_target all $usb_bd
foreach generated_file [get_files -all -quiet -filter {FILE_TYPE == "BMM" || FILE_TYPE == "ELF"}] {
    set_property USED_IN_IMPLEMENTATION false $generated_file
}

close_project
exit
