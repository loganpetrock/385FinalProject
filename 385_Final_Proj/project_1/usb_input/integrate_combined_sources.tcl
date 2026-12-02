# Idempotently add a one-bitstream HDMI + USB target to project_1.xpr.

set script_dir [file normalize [file dirname [info script]]]
set project_dir [file normalize [file join $script_dir ..]]
set project_file [file join $project_dir project_1.xpr]
set source_root [file join $project_dir project_1.srcs]

open_project $project_file

if {[get_filesets -quiet combined_sources] eq ""} {
    create_fileset -srcset combined_sources
}
if {[get_filesets -quiet combined_constrs] eq ""} {
    create_fileset -constrset combined_constrs
}

set combined_source_files [list \
    [file join $source_root combined_sources new gb_usb_top.sv] \
    [file join $source_root sources_1 new CPU_top.sv] \
    [file join $source_root sources_1 new Latency_Controller.sv] \
    [file join $source_root sources_1 new Memory_Wrapper.sv] \
    [file join $source_root sources_1 new gb_cpu_ppu_top.sv] \
    [file join $source_root sources_1 new gb_cpu_wrapper.sv] \
    [file join $source_root sources_1 new gb_framebuffer.sv] \
    [file join $source_root sources_1 new gb_keyboard_mapper.sv] \
    [file join $source_root sources_1 new gb_ppu.sv] \
    [file join $source_root sources_1 new gb_ppu_wrapper.sv] \
    [file join $source_root sources_1 new gb_video_scaler.sv] \
    [file join $source_root sources_1 new sm83_wrapper.sv] \
    [file join $source_root sources_1 new video_timing_720p.sv] \
    [file join $project_dir .. .. 385_Final_CPU T80 T80_Pack.vhd] \
    [file join $project_dir .. .. 385_Final_CPU T80 T80_ALU.vhd] \
    [file join $project_dir .. .. 385_Final_CPU T80 T80_MCode.vhd] \
    [file join $project_dir .. .. 385_Final_CPU T80 T80_Reg.vhd] \
    [file join $project_dir .. .. 385_Final_CPU T80 T80.vhd] \
    [file join $project_dir .. .. 385_Final_CPU T80 GBse.vhd] \
    [file join $source_root usb_sources new usb_input_top.sv] \
    [file join $source_root usb_sources new hex_driver.sv] \
    [file join $source_root usb_sources bd mb_block mb_block.bd]]

foreach source_file $combined_source_files {
    if {[get_files -quiet -of_objects [get_filesets combined_sources] $source_file] eq ""} {
        add_files -norecurse -fileset combined_sources $source_file
    }
}

# These belonged to the earlier USB + color-test-pattern checkpoint. The
# combined target now uses the real CPU/PPU pipeline instead.
set obsolete_combined_files [list \
    [file join $source_root sources_1 new gb_hdmi_top.sv] \
    [file join $source_root sources_1 new video_top.sv] \
    [file join $source_root sources_1 new test_pattern.sv]]
foreach obsolete_file $obsolete_combined_files {
    set combined_copy [get_files -quiet -of_objects [get_filesets combined_sources] $obsolete_file]
    if {$combined_copy ne ""} {
        remove_files -fileset combined_sources $combined_copy
    }
}

set combined_xdc [file join $source_root combined_constrs new gb_usb_top.xdc]
if {[get_files -quiet -of_objects [get_filesets combined_constrs] $combined_xdc] eq ""} {
    add_files -norecurse -fileset combined_constrs $combined_xdc
}

set_property top gb_usb_top [get_filesets combined_sources]
set_property top_auto_set 0 [get_filesets combined_sources]
update_compile_order -fileset combined_sources

if {[get_runs -quiet combined_synth_1] eq ""} {
    create_run combined_synth_1 \
        -part xc7s50csga324-2 \
        -flow {Vivado Synthesis 2022} \
        -strategy {Vivado Synthesis Defaults} \
        -srcset combined_sources \
        -constrset combined_constrs
}
if {[get_runs -quiet combined_impl_1] eq ""} {
    create_run combined_impl_1 \
        -part xc7s50csga324-2 \
        -flow {Vivado Implementation 2022} \
        -strategy {Vivado Implementation Defaults} \
        -constrset combined_constrs \
        -parent_run combined_synth_1
}

set_property AUTO_INCREMENTAL_CHECKPOINT 0 [get_runs combined_synth_1]
close_project
exit
