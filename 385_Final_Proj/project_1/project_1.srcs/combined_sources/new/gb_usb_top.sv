//  final-project checkpoint top level file for partner b demo (hdmi output and usb input)
//
// both can run individually from their top files or run together with this top file

module gb_usb_top (
    input  logic       Clk, //clk
    input  logic       reset_rtl_0, //reset

    output logic       hdmi_tmds_clk_n, //tmds signals
    output logic       hdmi_tmds_clk_p,
    output logic [2:0] hdmi_tmds_data_n,
    output logic [2:0] hdmi_tmds_data_p,

    input  logic [0:0] gpio_usb_int_tri_i, //tri in
    output logic       gpio_usb_rst_tri_o, //tri out
    input  logic       usb_spi_miso, //spi control signals
    output logic       usb_spi_mosi,
    output logic       usb_spi_sclk,
    output logic       usb_spi_ss,

    input  logic       uart_rtl_0_rxd,
    output logic       uart_rtl_0_txd,

    output logic [7:0] hex_segA, //hex segments
    output logic [3:0] hex_gridA,
    output logic [7:0] hex_segB,
    output logic [3:0] hex_gridB
);

    gb_hdmi_top hdmi_system ( //instantiation
        .Clk              (Clk),
        .reset_rtl_0      (reset_rtl_0),
        .hdmi_tmds_clk_n  (hdmi_tmds_clk_n), //tmds signals
        .hdmi_tmds_clk_p  (hdmi_tmds_clk_p),
        .hdmi_tmds_data_n (hdmi_tmds_data_n),
        .hdmi_tmds_data_p (hdmi_tmds_data_p)
    );

    usb_input_top usb_system ( //instantiation
        .Clk                (Clk),
        .reset_rtl_0        (reset_rtl_0),
        .gpio_usb_int_tri_i (gpio_usb_int_tri_i),
        .gpio_usb_rst_tri_o (gpio_usb_rst_tri_o),
        .usb_spi_miso       (usb_spi_miso),
        .usb_spi_mosi       (usb_spi_mosi),
        .usb_spi_sclk       (usb_spi_sclk),
        .usb_spi_ss         (usb_spi_ss),
        .uart_rtl_0_rxd     (uart_rtl_0_rxd),
        .uart_rtl_0_txd     (uart_rtl_0_txd),
        .hex_segA           (hex_segA),
        .hex_gridA          (hex_gridA),
        .hex_segB           (hex_segB),
        .hex_gridB          (hex_gridB)
    );

endmodule
