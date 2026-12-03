# Generate the 100 MHz -> 200 MHz reference clock required by MIG's
# NO_BUFFER clk_ref_i configuration.

set script_dir [file dirname [file normalize [info script]]]
set project_dir [file normalize [file join $script_dir ..]]
set ip_root [file join $project_dir project_1.srcs sources_1 ip]
file mkdir $ip_root

create_project -in_memory -part xc7s50csga324-2
set_property target_language Verilog [current_project]
create_ip -name clk_wiz -vendor xilinx.com -library ip \
    -module_name ddr_ref_clk_wiz -dir $ip_root -force
set_property -dict [list \
    CONFIG.PRIM_SOURCE {Single_ended_clock_capable_pin} \
    CONFIG.PRIM_IN_FREQ {100.000} \
    CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {200.000} \
    CONFIG.USE_RESET {true} \
    CONFIG.RESET_TYPE {ACTIVE_HIGH} \
    CONFIG.USE_LOCKED {true}] [get_ips ddr_ref_clk_wiz]
generate_target all [get_ips ddr_ref_clk_wiz]
puts "DDR_REF_CLOCK_XCI=[get_property IP_FILE [get_ips ddr_ref_clk_wiz]]"
puts "DDR_REF_CLOCK_GENERATION_PASS"
