# Idempotently register the USB + HDMI + DDR3 final-system target.
set script_dir [file normalize [file dirname [info script]]]
set project_dir [file normalize [file join $script_dir ..]]
set source_root [file join $project_dir project_1.srcs]
open_project [file join $project_dir project_1.xpr]

if {[get_filesets -quiet combined_ddr3_sources] eq ""} {
    create_fileset -srcset combined_ddr3_sources
}
if {[get_filesets -quiet combined_ddr3_constrs] eq ""} {
    create_fileset -constrset combined_ddr3_constrs
}

set source_files [list \
    [file join $source_root combined_ddr3_sources new gb_usb_ddr3_top.sv] \
    [file join $source_root combined_ddr3_sources new gb_audio_test_tone.sv] \
    [file join $source_root sources_1 new CPU_top.sv] \
    [file join $source_root sources_1 new Latency_Controller.sv] \
    [file join $source_root sources_1 new Memory_Wrapper.sv] \
    [file join $source_root sources_1 new gb_apu_noise_channel.sv] \
    [file join $source_root sources_1 new gb_apu_wave_channel.sv] \
    [file join $source_root sources_1 new gb_apu_pulse.sv] \
    [file join $source_root sources_1 new gb_mbc1_mapper.sv] \
    [file join $source_root sources_1 new gb_mbc3_mapper.sv] \
    [file join $source_root sources_1 new gb_mbc5_mapper.sv] \
    [file join $source_root sources_1 new gb_clock_gen.sv] \
    [file join $source_root sources_1 new gb_boot_stub.sv] \
    [file join $source_root sources_1 new gb_timer.sv] \
    [file join $source_root sources_1 new gb_interrupt_ctrl.sv] \
    [file join $source_root sources_1 new gb_dma_ctrl.sv] \
    [file join $source_root sources_1 new gb_ppu_gbc.sv] \
    [file join $source_root sources_1 new gb_gbc_core.sv] \
    [file join $source_root sources_1 new gb_cpu_ppu_top.sv] \
    [file join $source_root sources_1 new gb_cpu_ppu_ddr3_core.sv] \
    [file join $source_root sources_1 new gb_cpu_wrapper.sv] \
    [file join $source_root sources_1 new gb_framebuffer.sv] \
    [file join $source_root sources_1 new gb_keyboard_mapper.sv] \
    [file join $source_root sources_1 new gb_uart_rom_source.sv] \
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

foreach source_file $source_files {
    if {[get_files -quiet -of_objects [get_filesets combined_ddr3_sources] $source_file] eq ""} {
        add_files -norecurse -fileset combined_ddr3_sources $source_file
    }
}

foreach constraint_file [list \
    [file join $source_root combined_constrs new gb_usb_top.xdc] \
    [file join $source_root combined_ddr3_constrs new gb_usb_ddr3_extra.xdc]] {
    if {[get_files -quiet -of_objects [get_filesets combined_ddr3_constrs] $constraint_file] eq ""} {
        add_files -norecurse -fileset combined_ddr3_constrs $constraint_file
    }
}
set_property PROCESSING_ORDER LATE [get_files \
    [file join $source_root combined_ddr3_constrs new gb_usb_ddr3_extra.xdc]]

set_property top gb_usb_ddr3_top [get_filesets combined_ddr3_sources]
set_property top_auto_set 0 [get_filesets combined_ddr3_sources]
update_compile_order -fileset combined_ddr3_sources

if {[get_runs -quiet combined_ddr3_synth_1] eq ""} {
    create_run combined_ddr3_synth_1 -part xc7s50csga324-2 \
        -flow {Vivado Synthesis 2022} -strategy {Vivado Synthesis Defaults} \
        -srcset combined_ddr3_sources -constrset combined_ddr3_constrs
}
if {[get_runs -quiet combined_ddr3_impl_1] eq ""} {
    create_run combined_ddr3_impl_1 -part xc7s50csga324-2 \
        -flow {Vivado Implementation 2022} \
        -strategy {Vivado Implementation Defaults} \
        -constrset combined_ddr3_constrs -parent_run combined_ddr3_synth_1
}
set_property AUTO_INCREMENTAL_CHECKPOINT 0 [get_runs combined_ddr3_synth_1]
close_project
exit
