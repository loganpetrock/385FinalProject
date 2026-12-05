# Standalone synthesis of the actual generated MIG plus cartridge subsystem.

set script_dir [file dirname [file normalize [info script]]]
set project_dir [file normalize [file join $script_dir ..]]
set source_dir [file join $project_dir project_1.srcs sources_1 new]
set xci_file [file join $project_dir project_1.srcs sources_1 ip \
                  mig_7series_0 mig_7series_0.xci]
set ref_xci_file [file join $project_dir project_1.srcs sources_1 ip \
                      ddr_ref_clk_wiz ddr_ref_clk_wiz.xci]
set report_dir [file join $script_dir reports]
file mkdir $report_dir

create_project -in_memory -part xc7s50csga324-2
set_property target_language Verilog [current_project]
read_ip $xci_file
read_ip $ref_xci_file
set_property generate_synth_checkpoint false [get_files $xci_file]
set_property generate_synth_checkpoint false [get_files $ref_xci_file]
generate_target synthesis [get_ips mig_7series_0 ddr_ref_clk_wiz]
source [file join $script_dir apply_urbana_mig_workaround.tcl]
apply_urbana_mig_workaround [file join $project_dir project_1.srcs sources_1 ip \
                                 mig_7series_0 mig_7series_0 user_design rtl \
                                 mig_7series_0_mig.v]
update_compile_order -fileset sources_1
read_verilog -sv [list \
    [file join $source_dir gb_checkpoint_rom_source.sv] \
    [file join $source_dir gb_uart_rom_source.sv] \
    [file join $source_dir gb_cartridge_rom_bridge.sv] \
    [file join $source_dir gb_async_req_rsp_bridge.sv] \
    [file join $source_dir gb_mig_rom_reader.sv] \
    [file join $source_dir gb_ddr3_rom_subsystem.sv] \
    [file join $source_dir gb_mig_rom_loader.sv] \
    [file join $source_dir gb_ddr3_rom_image_controller.sv] \
    [file join $source_dir gb_ddr3_mig_wrapper.sv]]

synth_design -mode out_of_context \
    -top gb_ddr3_mig_wrapper \
    -generic USE_CHECKPOINT_ROM_SOURCE=0 \
    -generic USE_UART_ROM_SOURCE=1 \
    -part xc7s50csga324-2

report_utilization -file [file join $report_dir mig_wrapper_utilization.rpt]
report_cdc -details -file [file join $report_dir mig_wrapper_cdc.rpt]
write_checkpoint -force [file join $report_dir gb_ddr3_mig_wrapper_synth.dcp]
puts "URBANA_MIG_WRAPPER_SYNTHESIS_PASS"
