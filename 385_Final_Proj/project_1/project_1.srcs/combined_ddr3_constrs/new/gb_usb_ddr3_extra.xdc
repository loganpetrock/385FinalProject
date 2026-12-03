# DDR-only additions to the proven USB/HDMI constraint set. MIG's generated
# constraints own all memory address/data/control pin placement.
set_property -dict {PACKAGE_PIN C1 IOSTANDARD LVDS_25} [get_ports sys_clk_p]
set_property -dict {PACKAGE_PIN B1 IOSTANDARD LVDS_25} [get_ports sys_clk_n]

set_property -dict {PACKAGE_PIN C13 IOSTANDARD LVCMOS33} [get_ports {LED[0]}]
set_property -dict {PACKAGE_PIN C14 IOSTANDARD LVCMOS33} [get_ports {LED[1]}]
set_property -dict {PACKAGE_PIN D14 IOSTANDARD LVCMOS33} [get_ports {LED[2]}]
set_property -dict {PACKAGE_PIN D15 IOSTANDARD LVCMOS33} [get_ports {LED[3]}]
set_property -dict {PACKAGE_PIN D16 IOSTANDARD LVCMOS33} [get_ports {LED[4]}]

set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 4 [current_design]
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]

# The 100 MHz CPU/USB/video clock and MIG UI clock originate from independent
# board oscillators. gb_async_req_rsp_bridge supplies the required two-flop
# synchronizers and handshake; timing these paths as synchronous creates a
# false 9.75 ns phase requirement and prevents the router from closing.
set_clock_groups -asynchronous \
    -group [get_clocks clk_100] \
    -group [get_clocks clk_pll_i]
